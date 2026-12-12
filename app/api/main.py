import time

from fastapi import FastAPI, Request, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

app = FastAPI(title="devops-platform API")

REQUESTS = Counter(
    "http_requests_total",
    "Nombre total de requêtes HTTP",
    ["method", "path", "status"],
)
LATENCY = Histogram(
    "http_request_duration_seconds",
    "Durée des requêtes HTTP en secondes",
    ["method", "path"],
)

TOPICS = [
    {
        "id": "terraform-aws",
        "title": "Infrastructure as Code sur AWS",
        "status": "done",
        "summary": "VPC multi-AZ (subnets publics/privés, NAT activable), state distant S3 "
                   "avec verrouillage, modules réutilisables, environnements dev et prod.",
        "tags": ["Terraform", "AWS", "VPC", "S3"],
    },
    {
        "id": "ci-cd",
        "title": "CI/CD GitHub Actions",
        "status": "done",
        "summary": "Plan Terraform commenté sur chaque PR, détection du drift, build et "
                   "smoke test des images, publication multi-architecture sur GHCR, "
                   "Dependabot, branche main protégée.",
        "tags": ["GitHub Actions", "GHCR", "Dependabot"],
    },
    {
        "id": "security",
        "title": "Sécurité de la chaîne",
        "status": "done",
        "summary": "Authentification de la CI sur AWS par OIDC (aucune clé stockée), "
                   "scan Trivy des images et du Terraform, actions épinglées par SHA, "
                   "conteneurs non-root, registre des risques acceptés.",
        "tags": ["OIDC", "Trivy", "DevSecOps"],
    },
    {
        "id": "linux",
        "title": "Linux et dépannage",
        "status": "done",
        "summary": "Méthode de diagnostic et scénarios pratiqués : service en échec, "
                   "disque plein, port occupé, limites, droits d'accès.",
        "tags": ["systemd", "Bash", "Troubleshooting"],
    },
    {
        "id": "docker",
        "title": "Conteneurisation",
        "status": "done",
        "summary": "Images multi-stage non-root avec healthcheck, multi-architecture "
                   "(amd64 + arm64), reverse proxy Nginx, stack Docker Compose.",
        "tags": ["Docker", "Compose", "Nginx"],
    },
    {
        "id": "observability",
        "title": "Observabilité",
        "status": "done",
        "summary": "Métriques Prometheus de l'API et des conteneurs (cAdvisor), dashboard "
                   "Grafana provisionné sur les golden signals, règles d'alerte.",
        "tags": ["Prometheus", "Grafana", "cAdvisor"],
    },
    {
        "id": "kubernetes",
        "title": "Kubernetes et GitOps",
        "status": "planned",
        "summary": "Déploiement avec Helm, Traefik et Gateway API, probes, autoscaling, "
                   "déploiement continu avec ArgoCD.",
        "tags": ["Kubernetes", "Helm", "ArgoCD"],
    },
]


@app.middleware("http")
async def metrics_middleware(request: Request, call_next):
    start = time.perf_counter()
    response = await call_next(request)
    # On étiquette avec le modèle de route ("/items/{id}") et non l'URL brute :
    # sinon chaque URL inconnue créerait une nouvelle série dans Prometheus
    # (explosion de cardinalité). Les URL sans route connue sont regroupées.
    route = request.scope.get("route")
    path = route.path if route else "unmatched"
    if path != "/metrics":
        LATENCY.labels(request.method, path).observe(time.perf_counter() - start)
        REQUESTS.labels(request.method, path, str(response.status_code)).inc()
    return response


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/topics")
def list_topics():
    return TOPICS


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)