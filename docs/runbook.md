# Operational Runbook — TaskManager Platform

This runbook is referenced from `PrometheusRule` alert annotations.
Keep this document up to date when the system changes.

---

## Incident: High Error Rate

**Alert:** `BackendHighErrorRate`
**Severity:** Warning
**Threshold:** >5% of requests returning 5xx over a 5-minute window

### Triage steps

1. **Check pod health:**
   ```bash
   kubectl get pods -n taskmanager
   kubectl describe pod -n taskmanager -l app.kubernetes.io/component=backend
   ```

2. **Check recent logs:**
   ```bash
   kubectl logs -n taskmanager -l app.kubernetes.io/component=backend --tail=100 --since=5m
   ```

3. **Check database connectivity:**
   ```bash
   kubectl exec -n taskmanager deploy/taskmanager-backend -- \
     python3 -c "import asyncio; from database import wait_for_db; asyncio.run(wait_for_db(retries=1))"
   ```

4. **Check Postgres pod:**
   ```bash
   kubectl get pods -n taskmanager -l app.kubernetes.io/component=postgres
   kubectl exec -n taskmanager taskmanager-postgres-0 -- pg_isready -U taskuser -d taskdb
   ```

5. **Check Grafana dashboard:** `http://localhost:3000/d/taskmanager-app`
   - Look at "Request Rate by Status Code" panel for which endpoints are failing

### Resolution options

| Cause | Resolution |
|---|---|
| OOMKilled pods | Increase `backend.resources.limits.memory` in values.yaml; redeploy |
| DB unreachable | See [DB Connection Exhaustion](#incident-db-connection-exhaustion) |
| Bad deployment | Roll back: `argocd app rollback taskmanager` |
| Upstream dependency | Check Redis connectivity; if unavailable, task reads still work |

---

## Incident: DB Connection Exhaustion

**Alert:** `PostgresConnectionPoolExhausted`
**Severity:** Critical
**Threshold:** >80 active connections to taskdb

### Context

PostgreSQL default `max_connections=100`. With multiple backend replicas each holding async connections, this can be exhausted under load without a connection pooler.

### Triage steps

1. **Check active connections:**
   ```bash
   kubectl exec -n taskmanager taskmanager-postgres-0 -- \
     psql -U taskuser -d taskdb -c "SELECT count(*), state FROM pg_stat_activity GROUP BY state;"
   ```

2. **Identify long-running queries:**
   ```bash
   kubectl exec -n taskmanager taskmanager-postgres-0 -- \
     psql -U taskuser -d taskdb -c \
     "SELECT pid, now()-query_start AS duration, query, state FROM pg_stat_activity WHERE state != 'idle' ORDER BY duration DESC LIMIT 10;"
   ```

3. **Check backend replica count:**
   ```bash
   kubectl get hpa -n taskmanager
   kubectl get deployment taskmanager-backend -n taskmanager
   ```

### Resolution options

| Cause | Resolution |
|---|---|
| Too many replicas × connections | Scale down backend temporarily: `kubectl scale deploy taskmanager-backend --replicas=1 -n taskmanager` |
| Leaked connections | Restart backend: `kubectl rollout restart deployment/taskmanager-backend -n taskmanager` |
| Long-running transactions | Terminate: `kubectl exec ... -- psql -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE duration > interval '1 minute';"` |
| Structural | Long-term: add PgBouncer as a connection pooler |

---

## Incident: Pod Crash-Looping

**Alert:** `BackendPodCrashLooping`
**Severity:** Critical

### Triage steps

1. **Get container exit reason:**
   ```bash
   kubectl get pod -n taskmanager -l app.kubernetes.io/component=backend -o json \
     | python3 -c "import json,sys; [print(c.get('lastState',{})) for p in json.load(sys.stdin)['items'] for c in p['status']['containerStatuses']]"
   ```

2. **Get previous container logs:**
   ```bash
   kubectl logs -n taskmanager -l app.kubernetes.io/component=backend --previous --tail=50
   ```

3. **Common causes:**
   - `OOMKilled` → increase memory limit
   - `Error` with DB connection refused → Postgres not ready; check StatefulSet
   - `CrashLoopBackOff` immediately → likely configuration error; check ConfigMap and Secret

---

## Useful Commands Reference

```bash
# Get all pods with status
kubectl get pods -n taskmanager -o wide

# Watch pods in real-time
kubectl get pods -n taskmanager -w

# Exec into backend pod
kubectl exec -it -n taskmanager deploy/taskmanager-backend -- /bin/sh

# View ArgoCD app status
argocd app get taskmanager
argocd app sync taskmanager

# Force Prometheus to reload rules
kubectl rollout restart deployment/kube-prometheus-stack-prometheus -n monitoring

# Get Grafana admin password
kubectl get secret -n monitoring kube-prometheus-stack-grafana \
  -o jsonpath='{.data.admin-password}' | base64 -d
```
