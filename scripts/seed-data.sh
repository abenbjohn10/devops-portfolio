#!/usr/bin/env bash
# seed-data.sh — populate the API with sample tasks
set -euo pipefail

API_BASE="${API_BASE:-http://taskmanager.local/api}"
GREEN='\033[0;32m'; RED='\033[0;31m'; NC='\033[0m'

success() { echo -e "${GREEN}[OK]${NC} $*"; }
fail()    { echo -e "${RED}[FAIL]${NC} $*"; }

post_task() {
  local title="$1"
  local description="$2"
  local completed="${3:-false}"
  local response
  response=$(curl -sf -X POST "${API_BASE}/tasks/" \
    -H "Content-Type: application/json" \
    -d "{\"title\": \"${title}\", \"description\": \"${description}\", \"completed\": ${completed}}")
  if [[ $? -eq 0 ]]; then
    local id
    id=$(echo "$response" | python3 -c "import json,sys; print(json.load(sys.stdin)['id'])" 2>/dev/null)
    success "Created task #${id}: ${title}"
  else
    fail "Failed to create task: ${title}"
  fi
}

echo "Seeding sample tasks at ${API_BASE}..."
echo ""

post_task "Set up Minikube cluster" "Install and configure local Kubernetes with minikube start --cpus=4 --memory=8192" "true"
post_task "Write FastAPI backend" "Implement CRUD endpoints for tasks with SQLAlchemy async ORM" "true"
post_task "Build multi-stage Docker images" "Separate build and runtime stages to minimise image size" "true"
post_task "Deploy with ArgoCD App-of-Apps" "Bootstrap all applications via a single root ArgoCD Application" "false"
post_task "Configure kube-prometheus-stack" "Install Prometheus + Grafana with persistent storage and custom dashboards" "false"
post_task "Write SLO burn-rate alerts" "Implement multi-window burn-rate alerting following Google SRE workbook" "false"
post_task "Add Trivy security scanning to CI" "Scan Docker images for CVEs and upload SARIF to GitHub Security tab" "false"
post_task "Document architecture with Mermaid" "Write architecture.md with system diagram and component descriptions" "false"
post_task "Write runbook for incident response" "Document high error rate and DB exhaustion incident scenarios" "false"
post_task "Prepare interview talking points" "Review ADRs, explain tradeoffs, practice liveness vs readiness explanation" "false"

echo ""
success "Seed data complete! Visit http://taskmanager.local to see tasks."
