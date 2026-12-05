# devops-platform

Projet perso d'infrastructure as code : AWS avec Terraform, puis Kubernetes (Helm, Vault, ingress) en local.

## Structure
- `bootstrap/` : bucket S3 pour le state Terraform distant
- `modules/` : modules Terraform réutilisables (VPC, IAM…)
- `envs/dev/` : environnement de dev

## Statut
En cours.

## Utilisation
make plan ENV=dev
make apply ENV=prod