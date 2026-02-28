# ADR 002: Helm for Kubernetes packaging over raw manifests

**Date:** 2025-01-01
**Status:** Accepted

## Context

We need to package Kubernetes manifests for the TaskManager services. Options:

1. **Raw YAML manifests** — simple, no tooling, but duplication across environments
2. **Kustomize** — overlay-based; good for small differences but awkward for conditional resources
3. **Helm** — templated chart with values files; the de facto standard; supported natively by ArgoCD

## Decision

Use Helm with a single `taskmanager` chart and separate values files per environment:
- `values.yaml` — production-aligned defaults
- `values-dev.yaml` — lower replicas, disabled HPA/PDB
- `values-prod.yaml` — higher replicas, PDB, resource increases

## Consequences

**Positive:**
- Single chart definition; environment differences expressed as value overrides only
- ArgoCD has first-class Helm support
- Helm templating enables conditional resources (`{{- if .Values.redis.enabled }}`)
- `helm lint` and `helm template` enable local validation without a cluster
- Industry-standard; easy to hand off

**Negative:**
- Template syntax (`{{ }}`) adds cognitive overhead vs plain YAML
- `_helpers.tpl` requires understanding of Go templating
- Chart versioning (`version` vs `appVersion`) can be confusing initially

## Note on version vs appVersion

`version` tracks changes to the chart templates themselves.
`appVersion` tracks the application release (set by CI to the git SHA).
These must be kept separate — bumping `appVersion` is idempotent; bumping `version` triggers Helm upgrade detection.
