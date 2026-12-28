FROM nginxinc/nginx-unprivileged:1.31-alpine

# Applique les correctifs de sécurité Alpine publiés depuis la construction de l'image
# de base (root nécessaire pour apk, puis retour à l'utilisateur non-root plus bas).
USER root
# CACHE_DATE (date du jour, passée par la CI) : sans elle, le cache des couches
# resservirait le résultat d'un ancien "apk upgrade", avec des paquets vulnérables.
# Une valeur qui change invalide le cache de cette étape : reconstruite 1 fois par jour.
ARG CACHE_DATE
RUN apk upgrade --no-cache

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY index.html /usr/share/nginx/html/index.html

USER 101

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/healthz || exit 1
