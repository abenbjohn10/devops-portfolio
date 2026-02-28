# ADR 001: GitOps delivery with ArgoCD

**Date:** 2025-01-01
**Status:** Accepted

## Context

We need a way to deploy and update the TaskManager platform to Kubernetes. Options considered:

1. **kubectl apply** — manual, error-prone, no drift detection
2. **Helm + CI push** — CI pipeline runs `helm upgrade` directly; works but couples deployment to CI
3. **ArgoCD (GitOps pull model)** — cluster polls git; desired state is always in version control

## Decision

Use ArgoCD with the **App-of-Apps pattern**:
- A single root `Application` (app-of-apps) points at `k8s/argocd/apps/`
- Child `Application` manifests in that directory define each workload
- CI only updates image tags in `values.yaml`; ArgoCD handles the rest

## Consequences

**Positive:**
- Git is the single source of truth; every deployed state is auditable
- `selfHeal: true` prevents drift from manual `kubectl` changes
- `prune: true` removes orphaned resources automatically
- Easy rollback: `git revert` restores previous state
- ArgoCD UI provides visibility without kubectl access

**Negative:**
- Additional component to operate (ArgoCD itself)
- The "bootstrap" problem: ArgoCD must be installed before it can manage itself
- GitOps loop adds ~3 minutes of latency between code push and pod rollout (CI build + ArgoCD poll)

## Why App-of-Apps specifically?

The App-of-Apps pattern lets us bootstrap the entire platform with a single `kubectl apply`. ArgoCD then manages all child apps declaratively. This is more maintainable than applying each Application manifest individually and demonstrates understanding of real-world multi-service GitOps patterns.
