#!/usr/bin/env bash
# teardown.sh — clean reset of the local environment
set -euo pipefail

RED='\033[0;31m'; YELLOW='\033[1;33m'; GREEN='\033[0;32m'; NC='\033[0m'
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
success() { echo -e "${GREEN}[OK]${NC}    $*"; }

warn "This will delete the Minikube cluster and all local data."
read -rp "Are you sure? [y/N] " confirm
[[ "$confirm" =~ ^[Yy]$ ]] || { echo "Aborted."; exit 0; }

echo "Stopping Minikube..."
minikube stop 2>/dev/null || true

echo "Deleting Minikube cluster..."
minikube delete 2>/dev/null || true
success "Minikube cluster deleted"

echo "Removing /etc/hosts entry..."
sudo sed -i.bak '/taskmanager\.local/d' /etc/hosts 2>/dev/null || true
success "Hosts entry removed"

echo ""
success "Teardown complete. Run ./scripts/setup.sh to start fresh."
