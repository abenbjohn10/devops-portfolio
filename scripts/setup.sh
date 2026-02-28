#!/usr/bin/env bash
# setup.sh — idempotent bootstrap for the TaskManager DevOps portfolio project
# Run from the repo root: ./scripts/setup.sh
set -euo pipefail

ARGOCD_VERSION="v2.13.2"
MINIKUBE_CPUS="${MINIKUBE_CPUS:-4}"
MINIKUBE_MEMORY="${MINIKUBE_MEMORY:-8192}"
APP_HOST="taskmanager.local"

RED='\033[0;31m'; YELLOW='\033[1;33m'; GREEN='\033[0;32m'; BLUE='\033[0;34m'; NC='\033[0m'

info()    { echo -e "${BLUE}[INFO]${NC}  $*"; }
success() { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error()   { echo -e "${RED}[ERROR]${NC} $*" >&2; exit 1; }

# ── 1. Prerequisite check ─────────────────────────────────────────────────────
info "Checking prerequisites..."
for cmd in minikube kubectl helm argocd docker; do
  if ! command -v "$cmd" &>/dev/null; then
    error "Required tool '$cmd' not found. Please install it first."
  fi
  success "$cmd found: $(command -v "$cmd")"
done

# ── 2. Start Minikube ─────────────────────────────────────────────────────────
info "Starting Minikube (cpus=${MINIKUBE_CPUS}, memory=${MINIKUBE_MEMORY}MB)..."
if minikube status --format='{{.Host}}' 2>/dev/null | grep -q "Running"; then
  success "Minikube already running"
else
  minikube start \
    --cpus="${MINIKUBE_CPUS}" \
    --memory="${MINIKUBE_MEMORY}" \
    --driver=docker \
    --kubernetes-version=stable \
    --addons=ingress,metrics-server
  success "Minikube started"
fi

# Enable addons idempotently
for addon in ingress metrics-server; do
  minikube addons enable "$addon" 2>/dev/null || true
done

# ── 3. /etc/hosts entry ───────────────────────────────────────────────────────
MINIKUBE_IP="$(minikube ip)"
info "Minikube IP: ${MINIKUBE_IP}"

if grep -q "${APP_HOST}" /etc/hosts 2>/dev/null; then
  warn "${APP_HOST} already in /etc/hosts — skipping (verify it points to ${MINIKUBE_IP})"
else
  echo "Adding ${APP_HOST} to /etc/hosts (requires sudo)..."
  echo "${MINIKUBE_IP} ${APP_HOST}" | sudo tee -a /etc/hosts > /dev/null
  success "Added ${MINIKUBE_IP} ${APP_HOST} to /etc/hosts"
fi

# ── 4. Create namespaces ──────────────────────────────────────────────────────
info "Creating namespaces..."
for ns in argocd taskmanager monitoring; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done
success "Namespaces ready"

# ── 5. Install ArgoCD ─────────────────────────────────────────────────────────
info "Installing ArgoCD ${ARGOCD_VERSION}..."
ARGOCD_INSTALL_URL="https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"

if kubectl get deployment argocd-server -n argocd &>/dev/null; then
  success "ArgoCD already installed"
else
  kubectl apply -n argocd -f "${ARGOCD_INSTALL_URL}"
  success "ArgoCD manifests applied"
fi

info "Waiting for ArgoCD server rollout..."
kubectl rollout status deployment/argocd-server -n argocd --timeout=300s
success "ArgoCD server ready"

# ── 6. Login to ArgoCD CLI ────────────────────────────────────────────────────
info "Logging into ArgoCD CLI..."
ARGOCD_PASSWORD="$(kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d)"

kubectl port-forward svc/argocd-server -n argocd 8080:443 &>/dev/null &
PF_PID=$!
sleep 3

argocd login localhost:8080 \
  --username admin \
  --password "${ARGOCD_PASSWORD}" \
  --insecure 2>/dev/null
success "ArgoCD CLI logged in"

# ── 7. Apply AppProject and App-of-Apps ───────────────────────────────────────
info "Applying ArgoCD AppProject..."
kubectl apply -f k8s/argocd/projects/portfolio-project.yaml

info "Applying App-of-Apps root application..."
kubectl apply -f k8s/argocd/apps/app-of-apps.yaml

success "App-of-Apps applied — ArgoCD will now sync all child apps"

# ── 8. Wait for all apps to be Synced + Healthy ───────────────────────────────
info "Waiting for all ArgoCD applications to become Healthy (timeout: 10m)..."
TIMEOUT=600
ELAPSED=0
INTERVAL=15

while true; do
  if [[ $ELAPSED -ge $TIMEOUT ]]; then
    warn "Timeout waiting for apps — check ArgoCD UI at http://localhost:8080"
    break
  fi

  DEGRADED=$(argocd app list -o json 2>/dev/null \
    | python3 -c "
import json, sys
apps = json.load(sys.stdin)
degraded = [a['metadata']['name'] for a in apps
            if a.get('status', {}).get('health', {}).get('status') not in ('Healthy', 'Progressing')]
print(' '.join(degraded))
" 2>/dev/null || echo "")

  if [[ -z "$DEGRADED" ]]; then
    success "All applications are Healthy!"
    break
  fi

  info "Waiting for: ${DEGRADED} (${ELAPSED}s elapsed)..."
  sleep "$INTERVAL"
  ELAPSED=$((ELAPSED + INTERVAL))
done

kill "$PF_PID" 2>/dev/null || true

# ── 9. Print summary ──────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}══════════════════════════════════════════${NC}"
echo -e "${GREEN}  TaskManager Platform is ready!          ${NC}"
echo -e "${GREEN}══════════════════════════════════════════${NC}"
echo ""
echo -e "  Application:   ${BLUE}http://${APP_HOST}${NC}"
echo -e "  ArgoCD UI:     ${BLUE}http://localhost:8080${NC}  (run ./scripts/port-forward.sh)"
echo -e "  Grafana:       ${BLUE}http://localhost:3000${NC}  (run ./scripts/port-forward.sh)"
echo -e "  Prometheus:    ${BLUE}http://localhost:9090${NC}  (run ./scripts/port-forward.sh)"
echo ""
echo -e "  ArgoCD admin password: ${YELLOW}${ARGOCD_PASSWORD}${NC}"
echo -e "  Grafana admin password: ${YELLOW}portfolio-grafana-admin${NC}"
echo ""
echo -e "  Next: run ${BLUE}./scripts/seed-data.sh${NC} to populate sample tasks"
echo ""
