# devops-platform

Projet personnel de plateforme DevOps sur AWS, construit pour pratiquer les outils et les bonnes pratiques DevOps / Platform Engineering : infrastructure as code avec Terraform, CI/CD GitHub Actions, application conteneurisée publiée sur un registre, sécurité (OIDC, moindre privilège, conteneurs non-root), maîtrise des coûts et détection du drift.

> 🚧 En cours : la suite (Kubernetes, GitOps) est décrite dans la [feuille de route](#feuille-de-route).

## Architecture

### Infrastructure

```mermaid
flowchart LR
    dev[Développeur] -->|PR| gh[GitHub]
    gh -->|fmt / validate / tflint| ci[GitHub Actions]
    ci -->|jeton OIDC| sts[AWS STS]
    sts -->|identifiants temporaires<br/>rôle en lecture seule| ci
    ci -->|plan + commentaire sur la PR| gh
    ci -->|lecture state + verrou| s3[(Bucket S3<br/>state Terraform)]
    subgraph AWS eu-west-3
        s3
        vpcdev[VPC dev<br/>10.0.0.0/16]
        vpcprod[VPC prod<br/>10.1.0.0/16]
    end
```

Chaque VPC est réparti sur **2 zones de disponibilité**, avec un subnet public et un subnet privé par zone :

| Couche | dev | prod | Accès Internet |
|---|---|---|---|
| Subnets publics | `10.0.1.0/24`, `10.0.2.0/24` | `10.1.1.0/24`, `10.1.2.0/24` | Entrant et sortant via l'Internet Gateway |
| Subnets privés | `10.0.11.0/24`, `10.0.12.0/24` | `10.1.11.0/24`, `10.1.12.0/24` | Aucun par défaut, sortant via NAT Gateway (optionnelle) |

### Front public : S3 + CloudFront

```mermaid
flowchart LR
    user[Navigateur] -->|HTTPS| cf[CloudFront<br/>cache sur les edges<br/>en-têtes de sécurité]
    cf -->|requêtes signées OAC| s3[(Bucket S3 privé<br/>index.html)]
    user -.->|accès direct refusé : 403| s3
```

Le front est en ligne en permanence : https://d270gcw8lqzpnp.cloudfront.net. Le bucket reste privé : seule la distribution CloudFront peut le lire (Origin Access Control). HTTPS est fourni par le certificat CloudFront, et `http://` est redirigé vers `https://`. L'API sera branchée derrière la même URL (`/api/*`).

### Démo EC2 (activable à la demande)

```mermaid
flowchart LR
    internet((Internet)) -->|:80| alb[ALB<br/>subnets publics]
    alb -->|target group :8000<br/>health check /health| asg
    subgraph asg[Auto Scaling Group, subnets privés, 2 AZ]
        ec2a[EC2 Graviton<br/>API en conteneur]
        ec2b[EC2 Graviton<br/>API en conteneur]
    end
    asg -.->|HTTPS sortant| nat[NAT Gateway] -.-> internet
```

L'API tourne sur deux instances EC2 privées derrière un Application Load Balancer. L'Auto Scaling Group remplace automatiquement une instance dont l'application ne répond plus : lors d'un [test de panne](docs/aws-ec2-demo.md#test-de-panne-du-15122026--perte-brutale-dune-instance), la perte brutale d'une instance n'a causé aucune coupure totale, et la remplaçante a été lancée en moins de 30 s. La démo est éteinte par défaut, l'ALB et la NAT étant facturés à l'heure.

### Application et chaîne de livraison

```mermaid
flowchart LR
    pr[PR sur app/] --> build[Build des images<br/>+ smoke test Compose]
    build -->|merge sur main| publish[Build multi-architecture<br/>amd64 + arm64]
    publish --> ghcr[(GitHub Container Registry<br/>tags sha-xxxxxxx + latest)]

    user[Navigateur] -->|:8080| front[Nginx<br/>front statique]
    front -->|/api/*| api[API FastAPI<br/>réseau interne uniquement]
    prom[Prometheus] -->|scrape /metrics| api
    prom -->|scrape| cadvisor[cAdvisor<br/>conso. des conteneurs]
    grafana[Grafana<br/>dashboards provisionnés] -->|PromQL| prom
```

- **Front** : page servie par Nginx (non-root), qui affiche les thématiques du projet à partir de l'API.
- **API** : FastAPI, avec `/health`, `/topics` et `/metrics` (compteur de requêtes et histogramme de latence au format Prometheus).
- **Reverse proxy** : Nginx transmet `/api/*` à l'API. Un seul point d'entrée, l'API n'est pas exposée, et pas de problème de CORS.
- **Observabilité** (profil Compose `monitoring`) : Prometheus collecte les métriques de l'API et de cAdvisor toutes les 15 s et évalue les règles d'alerte ; Grafana affiche un dashboard construit sur les golden signals (trafic, erreurs, latence, saturation).

## Structure du dépôt

```
.
├── app/
│   ├── api/                # API FastAPI + Dockerfile multi-stage
│   └── front/              # Page statique, config Nginx (reverse proxy) + Dockerfile
├── bootstrap/              # Prérequis du compte : bucket du state + rôle OIDC pour la CI
├── modules/
│   ├── vpc/                # VPC multi-AZ, subnets publics/privés, IGW, route tables, NAT optionnelle
│   ├── github-oidc/        # Fédération GitHub Actions → AWS (sans clé d'accès)
│   ├── web-asg/            # Démo EC2 : ALB, target group, Auto Scaling Group, rôle SSM
│   └── static-site/        # Front statique : bucket S3 privé + CloudFront (OAC, HTTPS)
├── platform/               # Code unique pour tous les environnements
│   └── envs/
│       ├── dev.tfvars
│       └── prod.tfvars
├── docs/                   # Dépannage Linux et Docker, incidents réels, registre de sécurité
├── monitoring/
│   ├── prometheus/         # Cibles à scraper (prometheus.yml) et règles d'alerte (alerts.yml)
│   └── grafana/            # Provisioning (source de données, dashboards) et dashboards JSON
├── .github/
│   ├── workflows/
│   │   ├── terraform.yml   # Checks Terraform sur chaque PR
│   │   ├── docker.yml      # Build, scan, smoke test et publication des images
│   │   ├── security.yml    # Scans Trivy (configuration, images publiées)
│   │   └── drift.yml       # Détection quotidienne du drift
│   └── dependabot.yml      # Mises à jour automatiques des dépendances
├── compose.yaml            # Stack locale : front + API, et observabilité via le profil monitoring
└── Makefile                # Point d'entrée des commandes Terraform
```

## Choix techniques

**State Terraform**
- Stocké dans un bucket S3 versionné, chiffré, sans accès public, protégé par `prevent_destroy`.
- Verrouillage natif S3 (`use_lockfile`), sans DynamoDB.
- Configuration partielle du backend : le nom du bucket (qui contient le numéro de compte) n'est pas commité.
- Le bootstrap crée le bucket avec un state local, puis son state est migré dans le bucket lui-même.

**Un seul code pour tous les environnements**
- `dev` et `prod` partagent le même code (`platform/`), avec un fichier de valeurs et un state séparés par environnement.
- Le `Makefile` associe toujours le bon fichier de valeurs au bon state, pour éviter les erreurs d'environnement.

**Calcul (démo EC2)**
- Instances **en subnets privés, sans IP publique** : seul l'ALB est exposé. Les security groups sont chaînés : les instances n'acceptent que le security group de l'ALB, sur le seul port de l'API.
- **Pas de SSH** : accès aux instances par SSM Session Manager, avec un rôle IAM (aucune clé, aucun port 22 ouvert).
- **IMDSv2 obligatoire** et limité à l'instance : les conteneurs ne peuvent pas lire les identifiants du rôle. Disques chiffrés.
- Health check **ELB** dans l'Auto Scaling Group : une instance est remplacée si l'**application** ne répond plus, pas seulement si la VM tombe.
- Instances **Graviton (ARM)**, moins chères, rendues possibles par les images multi-architecture.

**Front statique (S3 + CloudFront)**
- Bucket **privé** avec les 4 verrous *Block Public Access* et sans ACL : CloudFront y accède par **Origin Access Control**, avec une bucket policy limitée à la distribution (`AWS:SourceArn`), ce qui évite qu'une autre distribution puisse le lire.
- **HTTPS** obligatoire (redirection 301), HTTP/2 et HTTP/3, compression, en-têtes de sécurité gérés par AWS (HSTS, X-Frame-Options, X-Content-Type-Options, Referrer-Policy).
- **Cache** : `index.html` n'ayant pas de nom versionné, il est mis en cache 60 s seulement. Une nouvelle version est visible en moins d'une minute, sans invalidation.
- Edges Europe et Amérique du Nord uniquement (`PriceClass_100`), les moins chers.

**Conteneurs**
- Images **multi-stage** sur des bases `slim` / `alpine` à version figée : légères et reproductibles.
- Dépendances installées avant la copie du code, pour profiter du cache des couches.
- Conteneurs **non-root**, `.dockerignore`, `HEALTHCHECK`, `CMD` en format exec (arrêt propre sur SIGTERM).
- Images **multi-architecture** (amd64 + arm64) : elles tournent nativement sur serveurs Intel, AWS Graviton et Mac Apple Silicon.

**Chaîne de livraison**
- Chaque image est taguée par **SHA de commit** (`sha-xxxxxxx`) en plus de `latest` : une version précise, traçable et réutilisable pour un retour arrière.
- **Cache des couches** dans GitHub Actions : le build de l'API passe de 46 s à 22 s quand les dépendances ne changent pas.
- **Smoke test** : la stack complète est démarrée avec Compose et testée à travers le reverse proxy avant chaque merge.

**Sécurité**
- La CI s'authentifie sur AWS via **OIDC** : aucune clé d'accès stockée dans GitHub.
- La trust policy n'accepte que ce dépôt (identifiants immuables du propriétaire et du dépôt), sur une PR ou sur `main`.
- Le rôle de la CI est en **lecture seule** : il lit l'infrastructure et le state, et ne peut écrire que le fichier de verrou.
- La publication des images utilise le `GITHUB_TOKEN` éphémère, avec le droit `packages: write` limité au seul job de build.
- **Dependabot** surveille les actions GitHub, les providers Terraform, les images de base Docker et les dépendances Python. Chaque mise à jour est validée par la CI avant le merge.
- **Trivy** scanne les images à chaque PR (CVE dans les paquets et les dépendances), le Terraform et les Dockerfiles (mauvaises configurations), et rescanne chaque semaine les images publiées. Les alertes HIGH et CRITICAL bloquent le merge. Chaque alerte traitée est consignée avec sa décision dans le [registre de sécurité](docs/security.md).
- Les actions sensibles sont **épinglées par SHA de commit** plutôt que par tag, suite à la compromission des tags de `trivy-action` en mars 2026.
- Branche `main` protégée : PR et CI verte obligatoires.

**Observabilité**
- Modèle **pull** de Prometheus : l'API expose `/metrics`, cAdvisor expose la consommation de chaque conteneur.
- Labels à **faible cardinalité** : les requêtes sont étiquetées avec le modèle de route (`/topics`) et non l'URL brute ; les URL inconnues sont regroupées sous `unmatched`, pour qu'un robot de scan ne crée pas des milliers de séries.
- Dashboard organisé selon les **4 golden signals**, et latence suivie en **p50 / p95** plutôt qu'en moyenne.
- Règles d'alerte avec délai (`for:`) pour éviter les fausses alertes : API indisponible (1 min), plus de 5 % d'erreurs 5xx, p95 au-dessus de 500 ms (5 min).
- **Tout est provisionné par fichiers** (source de données, dashboards) : rien n'est configuré à la main dans Grafana, tout est versionné et relu en PR.
- Services d'observabilité dans un **profil Compose** séparé : le smoke test de la CI ne démarre que l'application.

**Coûts**
- Le front (S3 + CloudFront) coûte quelques centimes par mois : il reste allumé en permanence en dev.
- La NAT Gateway (environ 1 $ par jour) et la démo EC2 (ALB + instances) sont **désactivées par défaut** et activables à la demande. Une validation Terraform empêche d'activer la démo sans la NAT. Le socle réseau (VPC, subnets), gratuit, reste en place.
- Les plans Terraform ne tournent que lorsqu'une PR modifie du Terraform.
- Budgets AWS avec alertes (zéro dépense et plafond mensuel).

## CI/CD

| Workflow | Déclencheur | Ce qu'il fait |
|---|---|---|
| `terraform.yml` | Chaque PR et chaque push sur `main` | Détecte si la PR touche du Terraform. Si oui : `fmt`, `validate` (par dossier), `tflint`, puis `plan` sur dev et prod, publié en commentaire de la PR. Sinon, les checks requis se terminent en succès sans rien exécuter |
| `docker.yml` | PR et push sur `main` touchant `app/` ou `compose.yaml` | Sur PR : build des images, scan Trivy des vulnérabilités et smoke test de la stack. Sur `main` : build multi-architecture et publication sur GHCR |
| `security.yml` | Chaque PR, chaque push sur `main`, chaque lundi | Scan Trivy des mauvaises configurations (Terraform, Dockerfiles). Le lundi : scan des images publiées sur GHCR |
| `drift.yml` | Chaque nuit, ou à la main | `plan -detailed-exitcode` sur dev et prod. En cas d'écart, ouvre une issue avec le plan. Elle est fermée automatiquement quand l'écart disparaît |
| Dependabot | Chaque semaine | PR de mise à jour groupées par écosystème (actions, Terraform, Docker, pip) |

Les vérifications Terraform tournent aussi en local avant chaque commit grâce à **pre-commit**.

## Utilisation

**Lancer l'application en local** (prérequis : Docker)

```bash
docker compose up -d --build
# puis ouvrir http://localhost:8080
```

**Lancer l'application avec l'observabilité**

```bash
docker compose --profile monitoring up -d --build
```

| Outil | Adresse | Accès |
|---|---|---|
| Application | http://localhost:8080 | — |
| Grafana | http://localhost:3000 | lecture anonyme, ou `admin` / `admin` (`GRAFANA_ADMIN_PASSWORD` pour le changer) |
| Prometheus | http://localhost:9090 | cibles : *Status → Targets*, alertes : *Alerts* |
| cAdvisor | http://localhost:8081 | interface brute |

**Utiliser les images publiées** (publiques, multi-architecture)

```bash
docker run -d -p 8000:8000 ghcr.io/thomas170/devops-platform/api:latest
curl localhost:8000/health
```

**Infrastructure** (prérequis : Terraform ≥ 1.10, AWS CLI configurée en SSO, tflint, pre-commit)

```bash
# Installer les hooks pre-commit
pre-commit install

# Configurer le backend (une seule fois)
cp platform/backend.hcl.example platform/backend.hcl   # puis renseigner le nom du bucket

# Planifier et appliquer
make plan ENV=dev
make apply ENV=prod

# Activer temporairement la NAT Gateway
make apply ENV=dev TF_ARGS="-var=enable_nat_gateway=true"

# Allumer la démo EC2, puis l'éteindre le jour même
make apply ENV=dev TF_ARGS="-var=enable_nat_gateway=true -var=enable_web_demo=true"
terraform -chdir=platform output -raw web_url
make apply ENV=dev
```

## Documentation

- [Dépannage Linux](docs/linux-troubleshooting.md) : méthode, commandes et scénarios pratiqués.
- [Dépannage Docker](docs/docker-troubleshooting.md) : commandes, bonnes pratiques et incidents réels.
- [Sécurité](docs/security.md) : scans Trivy, supply chain de la CI et registre des alertes traitées.
- [Démo EC2](docs/aws-ec2-demo.md) : architecture ALB + Auto Scaling Group, test de panne chronométré, dépannage.

## Feuille de route

- [x] Bootstrap (state S3, rôle OIDC)
- [x] Module VPC multi-AZ, environnements dev et prod
- [x] CI Terraform : lint, validation, plan commenté sur les PR, détection du drift
- [x] Application conteneurisée : API + front Nginx, Docker Compose, images multi-architecture publiées sur GHCR
- [x] Observabilité : Prometheus, Grafana, cAdvisor, règles d'alerte (en local avec Compose)
- [x] Scan de sécurité des images et du code (Trivy)
- [x] Démo EC2 : ALB + Auto Scaling Group multi-AZ, test de panne avec auto-guérison
- [x] Front public sur S3 + CloudFront (HTTPS, bucket privé, OAC)
- [ ] API en Lambda + API Gateway, servie derrière CloudFront (`/api/*`)
- [ ] Kubernetes : Helm, Ingress NGINX puis migration vers Traefik / Gateway API, Vault, autoscaling
- [ ] GitOps avec ArgoCD
- [ ] Gestion d'incident et postmortem
