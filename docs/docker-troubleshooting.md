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

### cAdvisor : panneaux CPU / mémoire vides dans Grafana
- **Symptôme** : les panneaux des conteneurs restent vides alors que la cible `cadvisor` est UP dans Prometheus.
- **Diagnostic 1** : `count by (name) (container_memory_working_set_bytes)` → `{} 13` : cAdvisor mesure bien les cgroups, mais aucune série n'a de label `name`, donc le filtre `name=~".+"` des panneaux élimine tout.
- **Fausse piste** : les logs de cAdvisor étaient remplis d'erreurs (`machine-id`, `product_name` introuvables) sans rapport avec le symptôme : propres à la VM de Docker Desktop.
- **Diagnostic 2** : `Cannot connect to the Docker daemon at unix:///var/run/docker.sock`. Sur Docker Desktop (Mac), monter tout `/var/run` ne suffit pas : il faut monter le socket explicitement.
- **Diagnostic 3** : après correction, nouveau message : `Registration of the docker container factory failed: ... /run/containerd/containerd.sock: no such file`. Docker 29 délègue les conteneurs à containerd, et cAdvisor doit lui parler aussi. Le socket existait bien dans la VM : vérifié avec `docker compose exec cadvisor ls -la /rootfs/run/containerd/`.
- **Correction** : monter les deux sockets (`/var/run/docker.sock` et `/run/containerd/containerd.sock`) en lecture seule → `Registration of the docker container factory successfully`, et les 5 conteneurs apparaissent avec leur nom.
- **À retenir** : chaque correction a fait apparaître une erreur plus précise ; ignorer les logs sans rapport avec le symptôme ; vérifier les hypothèses depuis l'intérieur du conteneur. Le socket Docker donne un contrôle total sur Docker : acceptable pour un outil de supervision local, à éviter en production.

### CI bloquée par Trivy sur des CVE déjà corrigées : le cache fige `apk upgrade`
- **Symptôme** : une PR Dependabot qui ne touche que les dépendances Python de l'API échoue sur `Build (front)` : Trivy trouve 6 CVE HIGH dans `busybox` `1.37.0-r32`, corrigées en `1.37.0-r35`. Le Dockerfile du front fait pourtant `apk upgrade` à chaque build.
- **Fausse piste** : la PR elle-même (dépendances Python) : le build de l'API, son scan et le smoke test passaient.
- **Diagnostic** : dans le log du build, `RUN apk upgrade --no-cache` → `CACHED`. Le cache des couches de la CI (`type=gha`) réutilisait la couche construite le 10 décembre. Pour une étape `RUN`, Docker compare le **texte** de la commande, pas son résultat : la ligne n'avait pas changé, donc il resservait les paquets de ce jour-là, alors qu'Alpine avait publié des correctifs depuis. (Les `COPY`, eux, comparent aussi le contenu des fichiers : pas de piège.)
- **Correction** : `ARG CACHE_DATE` juste avant `RUN apk upgrade`, et la CI passe la date du jour en `build-arg`. Une valeur d'`ARG` qui change invalide le cache des `RUN` qui suivent : la couche est reconstruite au premier build du jour, puis réutilisée le reste de la journée.
- **À retenir** : une commande qui va chercher quelque chose à l'extérieur (`apk`, `apt`, `pip` sans versions figées) donne un résultat qui change alors que son texte reste identique : le cache la fige. C'est un compromis : la pratique cible est de ne pas faire d'`upgrade` dans le Dockerfile, mais d'utiliser une base minimale et maintenue (distroless, image interne reconstruite chaque nuit), épinglée par digest et mise à jour par Dependabot / Renovate, avec un rebuild planifié.
