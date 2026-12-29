"""Point d'entrée Lambda : la même application FastAPI que dans le conteneur.

Mangum traduit l'événement Lambda (requête HTTP reçue par la Function URL) en
requête ASGI pour FastAPI, puis la réponse de FastAPI en réponse Lambda.
"""

from fastapi import FastAPI
from mangum import Mangum

from main import app

# CloudFront transmet le chemin complet (/api/topics). En local, c'est Nginx qui
# retire le préfixe /api (proxy_pass http://api:8000/) ; ici, on monte l'API sous /api.
root = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
root.mount("/api", app)

# lifespan="off" : pas d'événements de démarrage/arrêt à gérer dans l'application
handler = Mangum(root, lifespan="off")
