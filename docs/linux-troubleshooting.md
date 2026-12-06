# Linux troubleshooting

Fiche de référence construite en pratiquant des scénarios [SadServers](https://sadservers.com) (serveurs Linux cassés à réparer).
Objectif : une méthode reproductible sur n'importe quel service, plus les commandes qui vont avec.

## Méthode

1. **Constater le symptôme** : qu'est-ce qui ne marche pas, vu de l'extérieur ? (`curl`, `ss`, message d'erreur)
2. **État du service** : tourne-t-il ? (`systemctl status`)
3. **Logs** : pourquoi a-t-il planté ? (`journalctl -u`, `/var/log/<service>/`)
4. **Configuration** : la tester avant toute chose (`nginx -t`, etc.)
5. **Ressources** : disque, limites, droits (`df -h`, `/proc/<PID>/limits`, `ls -l`)
6. **Corriger** une seule chose à la fois
7. **Relancer** (`reload` si possible, sinon `restart`)
8. **Vérifier** depuis l'extérieur, puis relire les logs : un deuxième problème peut se cacher derrière le premier

## Services (systemd)

| Commande | Usage |
|---|---|
| `systemctl status <svc>` | état actuel + dernières lignes de logs |
| `journalctl -u <svc> -n 50` | historique des logs (`-f` en direct, `--since "10 min ago"`) |
| `systemctl cat <svc>` | fichier de service : commande de lancement, limites (`LimitNOFILE`…) |
| `systemctl list-units \| grep <nom>` | retrouver le nom exact d'un service |
| `systemctl reload <svc>` | relire la config sans coupure |
| `systemctl restart <svc>` | arrêt + relance (service planté, limites modifiées) |
| `systemctl daemon-reload` | obligatoire après modification d'un fichier `.service` |
| `nginx -t && systemctl reload nginx` | tester la config **avant** de recharger |

## Processus

| Commande | Usage |
|---|---|
| `ps aux \| grep <nom>` | trouver un processus et son PID |
| `ps -fp <PID>` | détail d'un processus, avec son parent (PPID) |
| `kill <PID>` | SIGTERM : arrêt propre, toujours en premier |
| `kill -9 <PID>` | SIGKILL : arrêt forcé, en dernier recours |
| `cat /proc/<PID>/limits` | limites réelles du processus (`Max open files`…) |
| `ulimit -n` | limite de fichiers ouverts du shell |

## Fichiers ouverts et réseau

| Commande | Usage |
|---|---|
| `lsof <fichier>` | quel processus utilise ce fichier |
| `lsof -p <PID>` | quels fichiers ce processus a ouverts |
| `fuser -v <fichier>` | alternative à `lsof` |
| `ss -tlnp` | ports TCP en écoute + programme associé (`-u` pour UDP) |
| `curl -I localhost` | le service répond-il, avec quel code HTTP |

## Disque

| Commande | Usage |
|---|---|
| `df -h` | espace libre par disque (vue d'en haut) |
| `df -i` | inodes disponibles (nombre de fichiers) |
| `du -sh <dossier>/* \| sort -h` | ce qui prend de la place dans un dossier |
| `find / -type f -size +100M 2>/dev/null` | gros fichiers |

## Recherche

**find** : cherche des fichiers par caractéristiques. `+N` = plus de, `-N` = moins de.

```bash
find /etc -name "*.conf"                     # par nom (toujours entre guillemets)
find . -iname "readme*"                      # sans tenir compte des majuscules
find . -type d                               # dossiers seulement (-type f : fichiers)
find . -size +10M                            # plus de 10 Mo (ne pas oublier l'unité)
find /var/log -mmin -10                      # modifiés il y a moins de 10 min (-mtime : jours)
find . -type f -empty                        # fichiers vides
find . -name "*.log" -exec ls -lh {} +       # lancer une commande sur les résultats
```

**grep** : cherche du texte dans des fichiers.

```bash
grep -rn "listen" /etc/nginx/                # récursif, avec numéros de ligne
grep -rli "password" .                       # noms des fichiers seulement, sans casse
grep -c ERROR app.log                        # compter les lignes
grep -v "^#" fichier.conf | grep -v "^$"     # config sans commentaires ni lignes vides
```

## Traitement de texte

```bash
head -n 5 fichier          # toujours regarder le format avant de découper
tail -f fichier            # suivre un log en direct
awk '{print $1}'           # 1re colonne (espaces multiples gérés ; -F: pour un autre séparateur)
cut -d, -f2                # 2e champ quand le séparateur est fixe (CSV)
sort | uniq -c | sort -nr | head   # top N des occurrences
wc -l                      # compter les lignes
```

Pièges :
- toujours `sort` avant `uniq` (il ne regroupe que les lignes adjacentes) ;
- `cut -d' '` casse sur les espaces multiples, `awk` non ;
- `sort -n` ne comprend pas les unités (`7G` < `923M`), utiliser `sort -h`.

## Pipes et redirections

| Symbole | Effet |
|---|---|
| `cmd1 \| cmd2` | sortie de cmd1 vers l'entrée de cmd2 |
| `>` / `>>` | vers un fichier (écraser / ajouter) |
| `<` | lire un fichier en entrée |
| `2>/dev/null` | jeter les erreurs |
| `> fichier 2>&1` | sortie et erreurs dans le même fichier |
| `\| tee fichier` | à l'écran et dans un fichier |

## Arborescence utile

| Dossier | Contenu |
|---|---|
| `/etc/<service>/` | configuration |
| `/var/log/<service>/` | logs |
| `/var/www/` | fichiers servis par un serveur web |
| `/opt/` | logiciels installés à la main |
| `/proc/<PID>/` | infos sur un processus en cours (dossier virtuel) |
| `/tmp/` | fichiers temporaires |

## Scénarios pratiqués

### Saint John : un processus écrit sans arrêt dans un log
- **Symptôme** : `/var/log/bad.log` grossit en continu.
- **Diagnostic** : `lsof /var/log/bad.log` donne le PID, `ps -fp <PID>` montre ce que c'est.
- **Correction** : `kill <PID>`, puis vérifier que la taille ne bouge plus.
- **À retenir** : en production, comprendre ce que fait un processus avant de le tuer.

### Saskatoon : quelle IP fait le plus de requêtes
- **Symptôme** : trouver l'IP la plus présente dans un access log.
- **Solution** :
  ```bash
  awk '{print $1}' access.log | sort | uniq -c | sort -nr | head -n 1 | awk '{print $2}'
  ```
- **À retenir** : construire la commande un pipe à la fois en regardant chaque résultat intermédiaire ; `uniq -c` ajoute des espaces en début de ligne, d'où `awk` plutôt que `cut`.

### Cape Town : Nginx ne répond plus (deux problèmes)
- **Problème 1** : Nginx ne démarre pas. `nginx -t` indique un `;` en trop ligne 1 de `/etc/nginx/sites-enabled/default`.
- **Problème 2** : après correction, erreur 500. `error.log` : `Too many open files`. `systemctl cat nginx` montre `LimitNOFILE=10`.
- **Correction** : retirer la limite dans le fichier de service, `daemon-reload`, `restart`, vérifier `curl -I localhost` → 200.
- **À retenir** : distinguer la config de l'application (`nginx -t`, `reload`) de celle du service systemd (`daemon-reload`, `restart`) ; toujours revérifier après une correction.

### Manhattan : PostgreSQL n'écrit plus
- **Symptôme** : Postgres ne démarre pas, impossible de créer son fichier `.pid`.
- **Diagnostic** : `df -h` montre un disque à 100 %, `du -sh /opt/pgdata/* | sort -h` révèle 8 Go de fichiers `.bk` à côté de 50 Mo de vraies données.
- **Correction** : supprimer les backups, `restart`, vérifier.
- **À retenir** : en production, déplacer plutôt que supprimer ; la vraie correction est de stocker les backups ailleurs et d'alerter quand un disque dépasse 80 %.

### Bucharest : connexion PostgreSQL refusée
- **Symptôme** : `psql -h 127.0.0.1 -U app1user -d app1` → `pg_hba.conf rejects connection`.
- **Diagnostic 1** : dans `pg_hba.conf`, des règles `host all all 0.0.0.0/0 reject` sont placées au-dessus des règles `trust` d'`app1user`. Postgres applique la **première règle qui correspond**, donc le refus.
- **Diagnostic 2** : après avoir remonté les règles, refus toujours présent. `SHOW hba_file;` révèle que Postgres lit un autre fichier (sous `/var/...`), pas celui de `/etc/postgresql/`.
- **Correction** : remettre les règles dans le bon ordre dans le fichier réellement chargé, puis `systemctl reload postgresql`.
- **À retenir** : ordonner les règles du plus précis au plus général (comme un pare-feu ou des NACL) ; quand une correction logique ne change rien, vérifier qu'on modifie le bon fichier (`SHOW hba_file;`, `nginx -T`, `systemctl cat`).

### Salta : conteneur Docker qui ne démarre pas
- **Symptôme** : l'application doit répondre sur `localhost:8888`, rien ne marche.
- **Problème 1** : `ss -tlnp` montre que Nginx occupe déjà le port 8888 → `systemctl stop nginx` + `disable`.
- **Problème 2** : `docker ps -a` montre le conteneur en `Exited`, `docker logs` → `Cannot find module '/usr/src/app/serve.js'`. Le `CMD` du Dockerfile lance `serve.js` alors que le fichier s'appelle `server.js`.
- **Correction** : corriger le Dockerfile, `docker build`, supprimer l'ancien conteneur, `docker run -d -p 8888:8888`, vérifier avec `curl`.
- **À retenir** : modifier le Dockerfile ne suffit pas, il faut reconstruire l'image ; arrêter un service gênant avec systemd plutôt qu'avec `kill` ; comparer les noms (copier-coller, autocomplétion) plutôt que relire.

## Docker (bases du dépannage)

| Commande | Usage |
|---|---|
| `docker ps -a` | tous les conteneurs, y compris arrêtés (`Exited (1)` = planté) |
| `docker logs <conteneur>` | sortie de l'application (`-f` pour suivre) |
| `docker images` | images disponibles |
| `docker build -t <nom> .` | reconstruire l'image après modification |
| `docker rm -f <conteneur>` | supprimer un conteneur |
| `docker run -d -p 8888:8888 --name <nom> <image>` | lancer en arrière-plan, port machine:conteneur |
