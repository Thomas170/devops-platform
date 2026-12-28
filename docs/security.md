# Sécurité

Comment le projet détecte les vulnérabilités et les mauvaises configurations, et registre des alertes traitées avec la décision prise pour chacune.

## Ce qui est scanné, et quand

| Scan | Cible | Question | Déclencheur | Workflow |
|---|---|---|---|---|
| Vulnérabilités des images | l'image construite : paquets système et bibliothèques | « L'image contient-elle des logiciels avec des CVE connues ? » | chaque PR touchant `app/` | `docker.yml` |
| Mauvaises configurations | le code : Terraform, Dockerfiles | « Ai-je mal configuré quelque chose ? » | chaque PR et chaque push sur `main` | `security.yml` |
| Images publiées | `api:latest` et `front:latest` sur GHCR | « Une faille a-t-elle été découverte depuis la publication ? » | chaque lundi, ou à la main | `security.yml` |

Règles appliquées : seules les sévérités **HIGH** et **CRITICAL** bloquent, et seules les vulnérabilités **avec un correctif disponible** sont prises en compte pour les images (`ignore-unfixed`).

## Supply chain de la CI

- L'action Trivy est **épinglée par SHA de commit** (`aquasecurity/trivy-action@<sha> # v0.36.0`) et non par tag : en mars 2026, la quasi-totalité des tags de `trivy-action` ont été déplacés vers du code malveillant qui volait les secrets des pipelines. Un SHA ne peut pas être déplacé.
- Dependabot met à jour le SHA et le commentaire de version.
- L'authentification sur AWS passe par OIDC (aucun secret longue durée à voler), et le rôle de la CI est en lecture seule.

## Comment traiter une alerte

1. **Supprimer** le composant s'il n'est pas utile à l'exécution (le plus efficace : moins de surface d'attaque).
2. **Corriger** en montant de version ou en appliquant les mises à jour de sécurité.
3. **Accepter le risque** seulement avec une justification écrite, au plus près du code concerné (`#trivy:ignore:<ID>` + commentaire), et l'ajouter au registre ci-dessous.

## Registre des alertes traitées

| Date | Cible | Alerte | Sévérité | Décision | Détail |
|---|---|---|---|---|---|
| 2026-12-10 | image `api` | `setuptools` 70.3.0, CVE-2025-47273 (path traversal) | HIGH | **Supprimé** | setuptools n'était pas installé directement : il était embarqué dans pip (`pip/_vendor/vendor.txt`), présent deux fois (venv et Python de base). pip ne sert qu'à l'installation : il est désinstallé des deux emplacements dans l'image finale. |
| 2026-12-10 | image `front` | 27 CVE dans les paquets Alpine de l'image de base (brotli, openssl, libxml2, zlib, musl, busybox…) | 1 CRITICAL, 26 HIGH | **Corrigé** | L'image `nginx-unprivileged` avait été construite avant les correctifs Alpine. `apk upgrade --no-cache` au build (en root), puis retour à l'utilisateur non-root. Compromis : un peu moins de reproductibilité contre les derniers correctifs de sécurité. |
| 2026-12-10 | `app/front/Dockerfile` | DS-0002 : aucune instruction `USER` | HIGH | **Corrigé** | L'image de base tournait déjà en non-root (utilisateur 101), mais implicitement. `USER 101` rendu explicite pour ne pas dépendre de l'image de base. |
| 2026-12-10 | `bootstrap/main.tf` | AWS-0132 : bucket du state chiffré sans clé KMS gérée par le client | HIGH | **Risque accepté** | Chiffrement SSE-S3 conservé : bucket privé, versionné, accès limité au rôle de CI, sans donnée sensible. Une clé KMS (environ 1 $/mois + droits IAM) se justifierait sur un compte de production. Exception ciblée sur la seule ressource concernée. |
| 2026-12-15 | `modules/web-asg/security.tf` | AWS-0107 : `alb-sg` autorise le port 80 depuis `0.0.0.0/0` | CRITICAL | **Risque accepté** | L'ALB est la porte d'entrée publique de l'application : l'ouverture à Internet est voulue, et limitée au seul port 80. Les instances, elles, n'acceptent que l'ALB. |
| 2026-12-15 | `modules/web-asg/security.tf` | AWS-0104 : `app-sg` autorise la sortie vers `0.0.0.0/0` | CRITICAL | **Risque accepté** | Sortie limitée au port 443 (dnf, GHCR, SSM), mais vers toutes les IP : celles de GHCR et des dépôts changent et ne peuvent pas être listées. Alternative en production : VPC endpoints et AMI préparée avec Packer. |
| 2026-12-15 | `modules/web-asg/alb.tf` | AWS-0053 : load balancer exposé publiquement | HIGH | **Risque accepté** | Même justification que AWS-0107 : l'ALB est le seul composant public, les instances sont en subnets privés. |
| 2026-12-15 | `modules/web-asg/alb.tf` | AWS-0054 : listener HTTP au lieu de HTTPS | CRITICAL | **Risque accepté** | Démo sans nom de domaine, donc sans certificat ACM, éteinte le jour même et sans donnée sensible. En production : listener 443 avec certificat ACM et redirection 80 → 443. |
| 2026-12-28 | `modules/static-site/s3.tf` | AWS-0132 : bucket du front chiffré sans clé KMS gérée par le client | HIGH | **Risque accepté** | Chiffrement SSE-S3 conservé : le contenu est un site public par nature. Le bucket reste privé (Block Public Access, accès par OAC uniquement). |
| 2026-12-28 | `modules/static-site/cloudfront.tf` | AWS-0011 : pas de WAF devant CloudFront | HIGH | **Risque accepté** | Site statique sans formulaire, sans authentification ni donnée sensible. Un WAF (environ 5 $/mois minimum) se justifiera devant l'API ou sur un site avec des entrées utilisateur. La protection DDoS de base (Shield Standard) reste active. |
| 2026-12-28 | `modules/static-site/cloudfront.tf` | AWS-0013 : version TLS minimale non définie | HIGH | **Risque accepté** | Avec le certificat par défaut `*.cloudfront.net`, la politique TLS est imposée par AWS et `minimum_protocol_version` ne s'applique pas. Avec un nom de domaine : certificat ACM (us-east-1) et `TLSv1.2_2021`. |
| 2026-12-28 | image `front` | 6 CVE dans `busybox` 1.37.0-r32 (CVE-2026-124747, CVE-2026-38754), corrigées en r35 | HIGH | **Corrigé** | Les correctifs n'étaient pas appliqués malgré `apk upgrade` : le cache des couches de la CI réutilisait une couche du 10 décembre. Couche invalidée une fois par jour (`ARG CACHE_DATE`). Détail dans [Dépannage Docker](docker-troubleshooting.md). |
