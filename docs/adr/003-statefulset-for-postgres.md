# ADR 003: StatefulSet for PostgreSQL over Deployment

**Date:** 2025-01-01
**Status:** Accepted

## Context

PostgreSQL needs to run in Kubernetes. Two options:

1. **Deployment + PersistentVolumeClaim** — simpler; but a Deployment provides no ordering or stable network identity
2. **StatefulSet** — provides stable pod names, stable network identities, and ordered PVC management

## Decision

Use a **StatefulSet** with a `volumeClaimTemplate` for PostgreSQL.

## Consequences

**Positive:**
- Stable pod name (`taskmanager-postgres-0`) — predictable for backup scripts and DR procedures
- Headless Service enables stable DNS: `taskmanager-postgres-0.taskmanager-postgres-headless.taskmanager.svc.cluster.local`
- `volumeClaimTemplate` creates a PVC per pod, surviving pod deletion (unlike a Deployment's PVC which can be shared/contested)
- Ordered startup/shutdown — pod 0 terminates before pod 1 (important for future read-replica setup)
- Matches how production Postgres operators (CloudNativePG, Zalando Postgres Operator) work under the hood

**Negative:**
- Slightly more complex than a Deployment
- StatefulSet rolling updates are ordered (slower than Deployment's parallel rollout)
- Scaling down does NOT automatically delete PVCs — manual cleanup needed

## Why not use a Postgres Helm chart?

For a portfolio project we write it ourselves to demonstrate understanding of StatefulSet mechanics. In production, use CloudNativePG or the Bitnami Postgres chart.
