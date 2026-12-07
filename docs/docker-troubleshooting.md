# Docker troubleshooting

Commandes, bonnes pratiques et incidents réels rencontrés en construisant la stack `devops-platform`.
Les bases Linux (processus, ports, disque) sont dans [linux-troubleshooting.md](linux-troubleshooting.md).

## Méthode

1. **Le conteneur tourne-t-il ?** `docker ps -a` (`Exited (1)` = planté, `(unhealthy)` = ne répond plus)
2. **Pourquoi s'est-il arrêté ?** `docker logs <conteneur>` : chercher la ligne `[emerg]`, `Error`, `FATAL`
3. **Ressources de la machine hôte** : port déjà pris, disque plein (y compris le disque de la VM Docker sur Mac)
4. **Corriger, reconstruire si besoin** (`--build`), relancer, vérifier depuis l'extérieur (`curl`)

## Commandes

| Commande | Usage |
|---|---|
| `docker ps -a` | tous les conteneurs, y compris arrêtés |
| `docker logs <conteneur>` | sortie de l'application (`-f` pour suivre) |
| `docker exec <conteneur> <cmd>` | lancer une commande dans un conteneur (`whoami`, `netstat -tln`…) |
| `docker images` | images disponibles |
| `docker build -t <nom> .` | construire une image |
| `docker run -d -p 8080:8080 --name <nom> <image>` | lancer en arrière-plan, port machine:conteneur |
| `docker rm -f <conteneur>` | supprimer un conteneur |
| `docker run --rm alpine df -h /` | espace du disque vu par les conteneurs (la VM sur Mac) |
| `docker system df` | ce qui occupe l'espace : images, conteneurs, volumes, cache (`-v` pour le détail) |
| `docker builder prune` | vider le cache de build |
| `docker image prune -a` | supprimer les images non utilisées par un conteneur |
| `docker container prune` | supprimer les conteneurs arrêtés |

**Docker Compose**

| Commande | Usage |
|---|---|
| `docker compose up -d --build` | (re)construire les images et lancer la stack en arrière-plan |
| `docker compose ps` | état des services |
| `docker compose logs -f <service>` | logs d'un service (nom du service, pas l'ID du conteneur) |
| `docker compose down` | arrêter et supprimer conteneurs et réseau |

Lecture de la colonne PORTS de `docker ps` :
- `0.0.0.0:8080->8080/tcp` : port **publié** sur la machine hôte ;
- `8000/tcp` : port ouvert **seulement dans le réseau Docker** (joignable par les autres conteneurs via le nom du service).

## Bonnes pratiques d'un Dockerfile

| Pratique | Pourquoi |
|---|---|
| Multi-stage | l'image finale ne contient que le résultat, sans les outils de build : plus légère, moins de failles |
| Base `slim` / `alpine` avec version figée | légère et build reproductible (jamais `latest`) |
| Dépendances copiées avant le code | le cache des couches évite de réinstaller les dépendances à chaque modification du code |
| Utilisateur non-root | moindre privilège ; souvent exigé par les clusters Kubernetes |
| `.dockerignore` | contexte de build léger, aucun secret ni `.venv` dans l'image |
| `HEALTHCHECK` | Docker sait si l'application répond, pas seulement si le processus tourne |
| Écoute sur `0.0.0.0` | sinon l'application n'écoute que sur le `localhost` du conteneur et le port publié ne répond pas |
| `CMD` en format tableau | l'application est le PID 1 et reçoit le SIGTERM : arrêt propre au lieu d'un SIGKILL |

## Incidents réels

### Port 8080 déjà utilisé au lancement de la stack
- **Symptôme** : `docker compose up` → `bind: address already in use` sur le port 8080.
- **Fausse piste** : le conteneur de l'API tournait, mais `docker ps` affichait `8000/tcp` (port non publié), il ne pouvait pas bloquer le 8080.
- **Diagnostic** : `lsof -i :8080` ne montrait rien sans `sudo`. `sudo lsof -iTCP:8080 -sTCP:LISTEN -n -P` → `httpd` (master en root, workers en `_www`). `ps -fp <PID>` → `/opt/homebrew/opt/httpd/bin/httpd`, parent `launchd` (PPID 1), lancé depuis mai 2025 : un Apache Homebrew oublié.
- **Correction** : `sudo brew services stop httpd` (via le gestionnaire de services, pas `kill`).
- **À retenir** : identifier qui tient le port, avec les droits suffisants, avant d'arrêter quoi que ce soit ; sur Mac, `ss` n'existe pas, `lsof` le remplace.

### Front Nginx en `Exited (1)` : disque de la VM Docker plein
- **Symptôme** : le conteneur front s'arrête au démarrage. `docker logs` → `mkdir() "/tmp/proxy_temp" failed (28: No space left on device)`.
- **Fausse piste** : le Mac avait encore 24 Go de libre (`df -h`), et `du` dans le repo ou `htop` ne concernaient pas Docker.
- **Diagnostic** : sur Mac, les conteneurs tournent dans une VM Linux avec son propre disque virtuel. `docker run --rm alpine df -h /` → 58,4 Go, **100 %**. `docker system df` → 21 Go de cache de build et 8 Go d'images inutilisées accumulés depuis 2 ans.
- **Correction** : `docker builder prune`, `docker image prune -a`, `docker container prune` → disque de la VM de 100 % à 15 %.
- **À retenir** : un conteneur dépend du disque de la machine qui le fait tourner ; vérifier **le bon disque** ; prévoir un nettoyage régulier du cache (en CI aussi).