# Démo EC2 : ALB + Auto Scaling Group

Déploiement de l'API sur des instances EC2 derrière un load balancer, avec auto-guérison. La démo est **désactivée par défaut** : elle s'allume pour une session de test, puis s'éteint le jour même (ALB et NAT sont facturés à l'heure).

Code : [`modules/web-asg`](../modules/web-asg), branché dans `platform/` derrière la variable `enable_web_demo`.

## Architecture

```mermaid
flowchart TB
    internet((Internet)) -->|HTTP :80| alb
    subgraph vpc[VPC dev 10.0.0.0/16]
        subgraph pub[Subnets publics, 2 AZ]
            alb[ALB<br/>alb-sg : 80 depuis Internet]
            nat[NAT Gateway]
        end
        tg[Target group<br/>:8000, GET /health]
        subgraph priv[Subnets privés, 2 AZ]
            subgraph asg[Auto Scaling Group : 2 à 4 instances]
                ec2a[EC2 t4g.micro<br/>AZ a]
                ec2b[EC2 t4g.micro<br/>AZ b]
            end
        end
    end
    alb -->|listener :80, forward| tg
    tg --> ec2a
    tg --> ec2b
    ec2a -.->|HTTPS sortant : dnf, GHCR, SSM| nat
    ec2b -.-> nat
    nat -.-> internet
```

| Brique | Rôle | Fichier |
|---|---|---|
| Security groups | `alb-sg` : 80 depuis Internet, sortie 8000 vers `app-sg` uniquement. `app-sg` : 8000 depuis `alb-sg` uniquement, sortie HTTPS | `security.tf` |
| Rôle IAM + instance profile | `AmazonSSMManagedInstanceCore` : accès aux instances par Session Manager, sans SSH ni port 22 | `iam.tf` |
| Launch template | AMI Amazon Linux 2023 ARM (lue dans SSM Parameter Store), IMDSv2 obligatoire, disque chiffré, `user_data` qui installe Docker et lance l'image GHCR | `compute.tf`, `user_data.sh.tftpl` |
| Auto Scaling Group | 2 instances sur 2 AZ, health check **ELB** (une instance dont l'appli ne répond plus est remplacée), délai de grâce de 300 s, instance refresh progressif, scaling sur 50 % de CPU | `compute.tf` |
| ALB, target group, listener | Point d'entrée public, health check `/health` toutes les 15 s, retrait des cibles en 30 s | `alb.tf` |

Choix à connaître :

- **Instances en subnets privés, sans IP publique** : seul l'ALB est exposé. Deux couches indépendantes protègent les instances : le routage (pas de route entrante depuis Internet) et les security groups (seul l'ALB est autorisé).
- **Graviton (ARM)** : environ 20 % moins cher qu'Intel, possible parce que l'image API est multi-architecture.
- **Une seule NAT** : l'AZ b sort par la NAT de l'AZ a. Compromis assumé pour la démo ; en production, une NAT par AZ.
- **Garde-fou** : une validation croisée refuse `enable_web_demo = true` sans `enable_nat_gateway = true`, sinon les instances ne peuvent pas installer Docker et sont remplacées en boucle.

## Lancer et arrêter la démo

```bash
# Allumer (18 ressources : 15 pour la démo, 3 pour la NAT)
make apply ENV=dev TF_ARGS="-var=enable_nat_gateway=true -var=enable_web_demo=true"

# Attendre que l'API réponde (user_data + 2 health checks : 1 à 2 min)
URL=$(terraform -chdir=platform output -raw web_url)
until curl -sf $URL/health; do sleep 10; done

# Éteindre : retour aux valeurs par défaut, le VPC (gratuit) est conservé
make apply ENV=dev
make plan ENV=dev   # "No changes"
```

Vérifier ensuite qu'aucune ressource payante ne reste :

```bash
aws ec2 describe-nat-gateways --query 'NatGateways[].[NatGatewayId,State]' --output table   # "deleted" ou vide
aws ec2 describe-addresses --query 'Addresses[].PublicIp' --output table                    # vide
aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName' --output table # vide
```

## Test de panne du 15/12/2026 : perte brutale d'une instance

**Objectif** : vérifier que le service survit à la perte d'une instance et que l'ASG la remplace seul.

**Méthode** : une sonde interroge `/health` à travers l'ALB toutes les 2 s, puis une instance est terminée brutalement (`aws ec2 terminate-instances`), ce qui simule un crash.

| Heure (Paris) | Événement | Depuis T0 |
|---|---|---|
| ~17:11:18 | Instance `i-0eb7…` (AZ b) terminée | T0 |
| 17:11:20 → 17:11:29 | Une requête sur deux en erreur : 502, puis 504 (timeout de 12 s) | +2 s |
| 17:11:41 | Retour au 200 continu : l'ALB a retiré la cible | **+23 s** |
| 17:11:46 | L'ASG constate la perte de l'instance | +28 s |
| 17:11:47 | L'ASG lance la remplaçante `i-01e5…`, dans l'AZ b | **+29 s** |
| ~17:13 | 2 instances `Healthy` / `InService`, une par AZ | ~+2 min |

**Résultat** : aucune coupure totale. Environ 20 s de dégradation partielle, puis capacité réduite (1 instance sur 2) sans erreur visible, et retour à l'état nominal sans intervention.

**Enseignements** :

- **Pourquoi une requête sur deux ?** L'ALB alterne entre les cibles et continue d'envoyer du trafic à l'instance mourante tant qu'il ne l'a pas retirée : 502 quand l'instance ferme ses connexions, 504 quand elle ne répond plus du tout.
- **L'ALB réagit avant l'ASG** (23 s contre 28 s) : le service est rétabli avant même que la remplaçante soit lancée. Les deux surveillent indépendamment.
- **L'ASG rééquilibre les AZ** : la remplaçante est lancée dans l'AZ qui a perdu son instance.
- **Crash ou arrêt planifié** : lors d'un arrêt planifié (scale-in, instance refresh, `aws autoscaling terminate-instance-in-auto-scaling-group`), l'instance est d'abord retirée du target group, les requêtes en cours terminent pendant le `deregistration_delay` (30 s), puis l'instance est éteinte. Le *connection draining* donne zéro erreur ; les erreurs observées ici sont propres au crash.

**Pistes d'amélioration** : réduire l'intervalle et le seuil du health check pour retirer une cible plus vite (au prix de plus de faux positifs), et faire réessayer les clients sur les 502 et 504.

## Dépannage

| Symptôme | Cause probable | Où regarder |
|---|---|---|
| Cibles `unhealthy`, instances remplacées en boucle (onglet *Activity* de l'ASG) | Le `user_data` échoue : pas de NAT, pas de route `0.0.0.0/0` dans la table privée, sortie bloquée par `app-sg`, ou image non publique | `/var/log/cloud-init-output.log` (SSM ou *Get system log* dans la console) |
| Cibles `unhealthy` alors que l'appli tourne | Port du target group ≠ port publié par Docker, ou `app-sg` n'autorise pas l'ALB sur ce port | *Health status details* dans le target group |
| 503 sur l'URL de l'ALB | Aucune cible saine (normal pendant les 1 à 2 premières minutes) | Target group, onglet *Targets* |
| Timeout sur l'URL de l'ALB | `alb-sg` n'autorise pas le port 80 depuis Internet | Règles entrantes de `alb-sg` |
| Instances jamais lancées | Image amd64 seule sur une instance ARM (`exec format error`), ou type d'instance indisponible dans l'AZ | Onglet *Activity* de l'ASG |

Session sur une instance, sans SSH (prérequis : `brew install --cask session-manager-plugin`) :

```bash
aws ssm start-session --target <instance-id>
sudo docker ps && sudo tail -50 /var/log/cloud-init-output.log
```

## Limites et suites

- Tag `latest` dans le `user_data` : une instance lancée plus tard peut tirer une autre version que ses voisines. En production : tag immuable `sha-xxxxxxx`, puis instance refresh pour déployer.
- Docker installé à chaque démarrage : une AMI préparée avec **Packer** démarrerait plus vite, sans dépendre des dépôts.
- Pas de HTTPS faute de nom de domaine : en production, listener 443 avec un certificat ACM et redirection 80 → 443.
- Les logs restent sur les instances : à envoyer vers CloudWatch.
- Pour des conteneurs, **ECS/Fargate** ou **Kubernetes** gèrent nativement placement, redémarrage, déploiement et logs. Cette démo montre les briques qu'ils utilisent en dessous.
