#!/usr/bin/env bash
# port-forward.sh — expose all UIs locally
# Usage: ./scripts/port-forward.sh [stop]
set -euo pipefail

PIDFILE="/tmp/taskmanager-port-forwards.pid"
GREEN='\033[0;32m'; BLUE='\033[0;34m'; YELLOW='\033[1;33m'; NC='\033[0m'

stop_forwards() {
  if [[ -f "$PIDFILE" ]]; then
    while read -r pid; do
      kill "$pid" 2>/dev/null || true
    done < "$PIDFILE"
    rm -f "$PIDFILE"
    echo -e "${YELLOW}Port forwards stopped.${NC}"
  else
    echo "No active port forwards found."
  fi
}

if [[ "${1:-}" == "stop" ]]; then
  stop_forwards
  exit 0
fi

stop_forwards 2>/dev/null || true
> "$PIDFILE"

echo -e "${GREEN}Starting port forwards...${NC}"

# ArgoCD
kubectl port-forward svc/argocd-server -n argocd 8080:443 &>/dev/null &
echo $! >> "$PIDFILE"
echo -e "  ArgoCD UI:   ${BLUE}http://localhost:8080${NC}"

# Grafana
kubectl port-forward svc/kube-prometheus-stack-grafana -n monitoring 3000:80 &>/dev/null &
echo $! >> "$PIDFILE"
echo -e "  Grafana:     ${BLUE}http://localhost:3000${NC}  (admin / portfolio-grafana-admin)"

# Prometheus
kubectl port-forward svc/kube-prometheus-stack-prometheus -n monitoring 9090:9090 &>/dev/null &
echo $! >> "$PIDFILE"
echo -e "  Prometheus:  ${BLUE}http://localhost:9090${NC}"

# Alertmanager
kubectl port-forward svc/kube-prometheus-stack-alertmanager -n monitoring 9093:9093 &>/dev/null &
echo $! >> "$PIDFILE"
echo -e "  Alertmanager: ${BLUE}http://localhost:9093${NC}"

# App (via Minikube ingress tunnel)
echo -e "  TaskManager: ${BLUE}http://taskmanager.local${NC}  (via Minikube ingress)"

echo ""
echo -e "PIDs saved to ${PIDFILE}"
echo -e "Run ${YELLOW}./scripts/port-forward.sh stop${NC} to close all forwards."
echo ""
echo "Press Ctrl-C to stop all port forwards..."
wait
