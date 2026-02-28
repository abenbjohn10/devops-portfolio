# TaskManager Platform — DevOps Portfolio Project

A production-grade multi-service application demonstrating the full DevOps lifecycle:
containerisation → local Kubernetes → GitOps delivery → observability.

```
Tech Stack
──────────
App:          Python FastAPI · Nginx · PostgreSQL · Redis
Containers:   Docker (multi-stage) · Docker Compose
Orchestration: Minikube (local Kubernetes)
Packaging:    Helm chart
GitOps:       ArgoCD (App-of-Apps)
CI:           GitHub Actions → GHCR
Monitoring:   kube-prometheus-stack · Custom Grafana dashboards · SLO alerts
```

## Architecture

```mermaid
graph LR
    DEV([Developer]) -->|git push| GHA[GitHub Actions CI]
    GHA -->|image| GHCR[(GHCR)]
    GHA -->|commit tag| REPO[(Git repo)]
    REPO -->|poll| ARGOCD[ArgoCD]
    ARGOCD -->|sync| K8S[Kubernetes]
    K8S --> FE[Frontend\nNginx]
    K8S --> BE[Backend\nFastAPI]
    K8S --> DB[(PostgreSQL\nStatefulSet)]
    BE -->|metrics| PROM[Prometheus]
    PROM --> GRAF[Grafana]
```

See [docs/architecture.md](docs/architecture.md) for the full diagram.

---

## Quick Start

### Prerequisites

```bash
# Required tools
brew install minikube kubectl helm argocd docker
```

### One-command bootstrap

```bash
git clone https://github.com/abenbjohn10/devops-portfolio.git
cd devops-portfolio
./scripts/setup.sh
```

This script (idempotent, safe to re-run):
1. Starts Minikube with ingress + metrics-server addons
2. Adds `taskmanager.local` to `/etc/hosts`
3. Installs ArgoCD (pinned to v2.13.2)
4. Applies the App-of-Apps — ArgoCD syncs everything else
5. Waits for all apps to be Healthy
6. Prints all URLs and credentials

### Local dev (Docker Compose)

```bash
cd apps
docker compose up --build
# → Frontend: http://localhost:3000
# → Backend API: http://localhost:8000
# → API docs: http://localhost:8000/docs
```

### Access UIs

```bash
./scripts/port-forward.sh
```

| URL | Credentials |
|---|---|
| `http://taskmanager.local` | — |
| `http://localhost:8080` (ArgoCD) | admin / see setup.sh output |
| `http://localhost:3000` (Grafana) | admin / portfolio-grafana-admin |
| `http://localhost:9090` (Prometheus) | — |

### Seed sample data

```bash
./scripts/seed-data.sh
```

---

## Project Structure

```
devops-portfolio/
├── .github/workflows/ci.yml        # Lint → test → build → push → update tag
├── apps/
│   ├── backend/                    # FastAPI, SQLAlchemy, /healthz /readyz /metrics
│   ├── frontend/                   # Nginx + vanilla JS task UI
│   └── docker-compose.yml          # 4-service local dev stack
├── helm/taskmanager/               # Helm chart (Deployments, StatefulSet, HPA, PDB, Ingress)
├── k8s/
│   ├── namespaces/                 # taskmanager, monitoring, argocd
│   └── argocd/
│       ├── apps/                   # app-of-apps, taskmanager-app, monitoring-app
│       ├── install/                # Pinned ArgoCD version reference
│       └── projects/               # AppProject RBAC scoping
├── monitoring/
│   ├── prometheus/values.yaml      # kube-prometheus-stack config
│   ├── prometheus/rules/           # PrometheusRules: error rate, latency, SLO burn-rate
│   └── grafana/dashboards/         # RED method + infrastructure dashboards (JSON in git)
├── scripts/                        # setup.sh, teardown.sh, port-forward.sh, seed-data.sh
├── tests/
│   ├── integration/                # pytest tests (run with SQLite, no Postgres needed)
│   └── smoke/smoke_test.sh         # curl-based post-deploy checks
└── docs/
    ├── architecture.md             # Mermaid system diagram
    ├── runbook.md                  # Incident response (referenced in alert annotations)
    ├── interview-prep.md           # Pre-written answers to common DevOps questions
    └── adr/                        # Architecture Decision Records
        ├── 001-gitops-with-argocd.md
        ├── 002-helm-over-raw-manifests.md
        └── 003-statefulset-for-postgres.md
```

---

## CI/CD Pipeline

The GitHub Actions workflow (`.github/workflows/ci.yml`) implements the full GitOps loop:

```
push to main
    │
    ├─ [lint-test]    ruff lint · pytest (SQLite) · hadolint Dockerfile lint
    │
    ├─ [build-push]   docker build → push to GHCR with sha-<gitsha> tag
    │                 trivy scan → upload SARIF to GitHub Security tab
    │
    └─ [update-manifests]  sed image tag in values.yaml
                           git commit "ci: update image to sha-<gitsha> [skip ci]"
                                │
                                ▼
                           ArgoCD detects drift → syncs cluster (~3min)
```

Key decisions:
- Images tagged `sha-<gitsha>` — traceable to the exact commit
- `[skip ci]` on the manifest commit prevents infinite loop
- Hadolint catches Dockerfile issues before a slow image build

---

## Monitoring

### Alerts

| Alert | Condition | Severity |
|---|---|---|
| `BackendHighErrorRate` | >5% 5xx over 5m | Warning |
| `BackendHighLatency` | P95 >1s over 5m | Warning |
| `PostgresConnectionPoolExhausted` | >80 connections | Critical |
| `BackendPodCrashLooping` | >3 restarts/min | Critical |
| `SLOAvailabilityFastBurn` | 14.4× burn rate | Critical |
| `SLOAvailabilitySlowBurn` | 6× burn rate | Warning |

### Dashboards

- **TaskManager — Application (RED):** Request rate, error rate, P50/P95/P99 latency
- **TaskManager — Infrastructure:** Pod CPU/memory, restart count, running pod count

Both dashboards are committed as JSON in `monitoring/grafana/dashboards/` and loaded via Grafana's sidecar ConfigMap mechanism.

---

## Verification Steps

```bash
# 1. Local dev
cd apps && docker compose up
curl http://localhost:8000/healthz      # → {"status":"ok"}
curl http://localhost:8000/readyz       # → {"status":"ready"}
curl http://localhost:3000              # → HTML page

# 2. Kubernetes
kubectl get pods -A                    # All pods Running

# 3. Integration tests
cd apps/backend
DATABASE_URL=sqlite+aiosqlite:///./test.db pytest ../../tests/integration -v

# 4. Smoke tests (against running cluster)
./tests/smoke/smoke_test.sh http://taskmanager.local

# 5. GitOps loop
# Push a change → watch GH Actions → values.yaml updated → ArgoCD syncs
argocd app get taskmanager             # Synced + Healthy
```

---

## Teardown

```bash
./scripts/teardown.sh
```

---

## Key Design Decisions

See [docs/adr/](docs/adr/) for full Architecture Decision Records.

| Decision | Rationale |
|---|---|
| ArgoCD App-of-Apps | Single bootstrap, all apps managed declaratively |
| Helm over raw YAML | Environment overrides via values files; ArgoCD-native |
| StatefulSet for Postgres | Stable pod identity, ordered PVC lifecycle |
| `sha-<gitsha>` image tags | Traceable; no mutable `latest` in production |
| Separate `/healthz` + `/readyz` | Correct probe semantics — avoids restart cascades |
| PodDisruptionBudget | Guarantees availability during voluntary disruptions |
| SLO burn-rate alerts | Multi-window approach reduces false positives |
| Grafana dashboards in git | Infrastructure as code applied to observability |
