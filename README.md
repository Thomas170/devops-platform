# devops-platform

Projet personnel d'infrastructure as code sur AWS, construit pour pratiquer les outils et les bonnes pratiques DevOps / Platform Engineering : Terraform, CI/CD GitHub Actions, sécurité (OIDC, moindre privilège), maîtrise des coûts et détection du drift.

> 🚧 En cours : la suite (application conteneurisée, Kubernetes, observabilité, GitOps) est décrite dans la [feuille de route](#feuille-de-route).

## Architecture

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

## Structure du dépôt

```
.
├── bootstrap/              # Prérequis du compte : bucket du state + rôle OIDC pour la CI
├── modules/
│   ├── vpc/                # VPC multi-AZ, subnets publics/privés, IGW, route tables, NAT optionnelle
│   └── github-oidc/        # Fédération GitHub Actions → AWS (sans clé d'accès)
├── platform/               # Code unique pour tous les environnements
│   └── envs/
│       ├── dev.tfvars
│       └── prod.tfvars
├── .github/workflows/
│   ├── terraform.yml       # CI sur chaque PR
│   └── drift.yml           # Détection quotidienne du drift
└── Makefile                # Point d'entrée des commandes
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

**Sécurité**
- La CI s'authentifie sur AWS via **OIDC** : aucune clé d'accès stockée dans GitHub.
- La trust policy n'accepte que ce dépôt (identifiants immuables du propriétaire et du dépôt), sur une PR ou sur `main`.
- Le rôle de la CI est en **lecture seule** : il lit l'infrastructure et le state, et ne peut écrire que le fichier de verrou.
- Branche `main` protégée : PR et CI verte obligatoires.

**Coûts**
- La NAT Gateway (environ 1 $ par jour) est **désactivée par défaut** et activable à la demande.
- Budgets AWS avec alertes (zéro dépense et plafond mensuel).

## CI/CD

| Workflow | Déclencheur | Ce qu'il fait |
|---|---|---|
| `terraform.yml` | Chaque PR et chaque push sur `main` | `fmt`, `validate` (par dossier), `tflint`, puis `plan` sur dev et prod, publié en commentaire de la PR (mis à jour à chaque push) |
| `drift.yml` | Chaque nuit, ou à la main | `plan -detailed-exitcode` sur dev et prod. En cas d'écart, ouvre une issue avec le plan. Elle est fermée automatiquement quand l'écart disparaît |

Les mêmes vérifications tournent en local avant chaque commit grâce à **pre-commit**.

## Utilisation

**Prérequis** : Terraform ≥ 1.10, AWS CLI configurée (profil SSO), tflint, pre-commit.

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
```

## Feuille de route

- [x] Bootstrap (state S3, rôle OIDC)
- [x] Module VPC multi-AZ, environnements dev et prod
- [x] CI : lint, validation, plan commenté sur les PR, détection du drift
- [ ] Application conteneurisée (Docker, bonnes pratiques, scan Trivy)
- [ ] Kubernetes : Helm, Ingress NGINX puis migration vers Traefik / Gateway API, Vault, autoscaling
- [ ] Observabilité : Prometheus, Grafana
- [ ] GitOps avec ArgoCD
- [ ] Gestion d'incident et postmortem