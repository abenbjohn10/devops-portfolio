# Architecture — TaskManager Platform

## System Diagram

```mermaid
graph TB
    subgraph "Developer Laptop"
        DEV[Developer]
        GIT[Git Push]
    end

    subgraph "GitHub"
        GH_ACTIONS[GitHub Actions CI]
        GHCR[GHCR Container Registry]
        GH_REPO[Repository\nhelm/taskmanager/values.yaml]
    end

    subgraph "Minikube Cluster"
        subgraph "argocd namespace"
            ARGOCD[ArgoCD Server]
            APP_OF_APPS[App-of-Apps\nApplication]
        end

        subgraph "taskmanager namespace"
            INGRESS[Nginx Ingress\ntaskmanager.local]
            FRONTEND[Frontend Pods\nNginx + HTML/JS]
            BACKEND[Backend Pods\nFastAPI x2]
            POSTGRES[PostgreSQL\nStatefulSet]
            REDIS[Redis\nDeployment]
            PDB[PodDisruptionBudget]
            HPA[HorizontalPodAutoscaler]
        end

        subgraph "monitoring namespace"
            PROMETHEUS[Prometheus]
            GRAFANA[Grafana]
            ALERTMGR[Alertmanager]
        end
    end

    DEV -->|git push| GIT
    GIT -->|trigger| GH_ACTIONS
    GH_ACTIONS -->|build + push image| GHCR
    GH_ACTIONS -->|commit tag update| GH_REPO
    GH_REPO -->|poll for changes| ARGOCD
    ARGOCD -->|manage| APP_OF_APPS
    APP_OF_APPS -->|sync Helm chart| INGRESS
    APP_OF_APPS -->|sync| FRONTEND
    APP_OF_APPS -->|sync| BACKEND
    APP_OF_APPS -->|sync| POSTGRES
    GHCR -->|pull image| BACKEND
    GHCR -->|pull image| FRONTEND

    INGRESS -->|/ route| FRONTEND
    INGRESS -->|/api/ route| BACKEND
    BACKEND -->|SQL queries| POSTGRES
    BACKEND -->|cache| REDIS
    BACKEND -->|/metrics| PROMETHEUS
    PROMETHEUS -->|query| GRAFANA
    PROMETHEUS -->|fire alerts| ALERTMGR
    HPA -->|scale| BACKEND
    PDB -->|protect| BACKEND
```

## Component Responsibilities

| Component | Role |
|---|---|
| **FastAPI backend** | REST API for task CRUD; exposes `/healthz`, `/readyz`, `/metrics` |
| **Nginx frontend** | Serves static HTML/JS; proxies `/api/*` to backend; handles SPA routing |
| **PostgreSQL** | Persistent task storage; deployed as StatefulSet for stable identity |
| **Redis** | Available for caching/session; currently wired but not heavily used |
| **Helm chart** | Packages all K8s manifests with environment-specific value overrides |
| **ArgoCD** | GitOps controller; detects drift and syncs cluster to git state |
| **GitHub Actions** | Builds images, runs tests, updates `values.yaml` image tags |
| **Prometheus** | Scrapes metrics from backend pods via ServiceMonitor |
| **Grafana** | Visualises RED metrics and infrastructure dashboards |
| **Alertmanager** | Routes alerts fired by PrometheusRules |

## GitOps Flow

```
Code change
    │
    ▼
GitHub Actions CI
    ├── lint (ruff)
    ├── test (pytest + SQLite)
    ├── hadolint (Dockerfile lint)
    ├── docker build + push → GHCR (sha-<gitsha>)
    ├── trivy scan → GitHub Security tab
    └── commit: "ci: update image to sha-<gitsha> [skip ci]"
            │
            ▼
        values.yaml updated in git
            │
            ▼ (ArgoCD polls every 3m)
        ArgoCD detects drift
            │
            ▼
        ArgoCD syncs Helm chart
            │
            ▼
        Rolling update: new pods → old pods removed
```

## Port Reference

| Service | Port | Access |
|---|---|---|
| Frontend | 80 (ClusterIP) | Via Ingress → `http://taskmanager.local` |
| Backend | 8000 (ClusterIP) | Via Ingress → `http://taskmanager.local/api/` |
| ArgoCD | 443 | `kubectl port-forward` → `localhost:8080` |
| Grafana | 80 | `kubectl port-forward` → `localhost:3000` |
| Prometheus | 9090 | `kubectl port-forward` → `localhost:9090` |
