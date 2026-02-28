# Interview Preparation — DevOps Portfolio Project

Pre-written answers to common questions. Read these before interviews, but use your own words.

---

## "Walk me through this project"

"This is a TaskManager platform I built from scratch to demonstrate the full DevOps lifecycle. The application itself is a FastAPI backend with a PostgreSQL database and a plain JavaScript frontend served by Nginx. But the application is just the vehicle — the real focus is the infrastructure around it.

I containerised everything with multi-stage Docker builds, wrote a Helm chart to package the Kubernetes deployment, and used ArgoCD for GitOps delivery. The CI pipeline on GitHub Actions builds and pushes images to GHCR, scans them with Trivy, then commits the new image tag back to git. ArgoCD detects that change and syncs the cluster. The full loop from code push to running pod takes about 3 minutes.

For observability I set up kube-prometheus-stack with custom PrometheusRules including SLO burn-rate alerts, and committed two Grafana dashboards to git so they're part of the codebase. I also wrote a runbook linked from the alert annotations, which is what an on-call engineer would actually need."

---

## "What's the difference between a liveness probe and a readiness probe?"

**Liveness probe** (`/healthz`): answers "is this process alive?" Kubernetes kills and restarts the pod if this fails. It should be lightweight and never check external dependencies — if the DB is down, that's not a reason to kill the process.

**Readiness probe** (`/readyz`): answers "is this pod ready to receive traffic?" Kubernetes removes the pod from the Service endpoint list if this fails. It *should* check external dependencies like the database.

**Why this distinction matters:** If you use the same check for both, you create a restart cascade — every pod restarts when the DB is temporarily unavailable, making recovery slower. My backend uses `/healthz` (always 200 if the process is alive) and `/readyz` (checks `SELECT 1` against Postgres).

---

## "Why did you use a StatefulSet for Postgres instead of a Deployment?"

A Deployment treats pods as interchangeable — it doesn't guarantee ordering, doesn't provide stable pod names, and PVC management is less predictable.

A StatefulSet gives Postgres three things it needs:
1. **Stable pod name** — `taskmanager-postgres-0` is always the primary; backup scripts can rely on this
2. **Stable DNS** — via the headless Service; useful for replication and pgBouncer config
3. **Ordered PVC lifecycle** — the `volumeClaimTemplate` creates a PVC *per pod* that survives pod deletion; scaling down doesn't automatically delete data

In production I'd use an operator like CloudNativePG, but writing this myself shows I understand what the operator is doing underneath.

---

## "What is the App-of-Apps pattern in ArgoCD?"

Instead of applying each ArgoCD `Application` manifest manually, the App-of-Apps pattern uses one root Application that points at a directory of other Application manifests. ArgoCD manages that directory, which means ArgoCD manages itself.

**Benefits:**
- Single bootstrap command (`kubectl apply -f app-of-apps.yaml`)
- Adding a new service = commit a new `Application` YAML; ArgoCD picks it up automatically
- All Application definitions are versioned in git

**The bootstrap problem:** ArgoCD must exist before it can manage itself, so the initial ArgoCD install is still done imperatively (in `setup.sh`). Everything after that is GitOps.

---

## "Why `[skip ci]` in the manifest commit message?"

The CI pipeline:
1. Builds and pushes a new Docker image
2. Commits the new image tag back to `values.yaml`

Without `[skip ci]`, that commit would trigger CI again, which would try to build another image and commit another tag — an infinite loop. The `[skip ci]` token tells GitHub Actions to ignore that commit as a trigger.

This is a production practice that shows awareness of CI feedback loop pitfalls. GitHub Actions supports both `[skip ci]` and `[no ci]`.

---

## "What would you change if this were a real production system?"

1. **Secrets management** — replace hardcoded Postgres passwords with External Secrets Operator pulling from Vault or AWS Secrets Manager. Currently secrets are in `values.yaml` which gets committed to git — never do this in production.

2. **Connection pooling** — add PgBouncer in front of Postgres. Each backend replica maintains async connections; at scale you can exhaust `max_connections=100`. PgBouncer multiplexes many app connections onto fewer DB connections.

3. **Multi-replica Postgres** — use CloudNativePG for a primary + replica setup with automatic failover. Our StatefulSet is a single point of failure.

4. **Image pull secrets** — GHCR is public in this portfolio, but in production you'd use `imagePullSecrets` with a service account token.

5. **Network policies** — restrict which pods can talk to Postgres and Redis. Currently any pod in the cluster can connect to the DB.

6. **RBAC** — narrow the `AppProject` permissions further; use least-privilege ServiceAccounts for each workload.

7. **Alertmanager routing** — wire alerts to PagerDuty or Slack with proper routing trees and escalation policies.

---

## "What's a burn-rate alert? Why is it better than a simple error rate alert?"

A simple error rate alert fires when the current error rate exceeds a threshold (e.g., >5% errors). The problem: it can fire for brief spikes that don't actually threaten the SLO, and it can miss slow persistent degradation that will exhaust the error budget over weeks.

**Burn-rate alerts** measure how fast you're consuming the error budget relative to the allowed rate:
- A 99.5% availability SLO means you can afford 0.5% errors over 30 days
- A burn rate of 1.0 exactly exhausts the budget in 30 days
- A burn rate of 14.4 exhausts it in ~2 hours

My alerts use the **multi-window approach** from the Google SRE Workbook:
- **Fast burn** (14.4×): 5m + 1h windows both elevated → page immediately
- **Slow burn** (6×): 1h + 6h windows both elevated → ticket/warning

The two-window check reduces false positives — a single 5-minute spike won't fire the fast-burn alert unless the 1h window is also elevated.

---

## "What does hadolint do and why did you add it to CI?"

Hadolint is a Dockerfile linter that catches common mistakes:
- Using `apt-get install` without `--no-install-recommends` (bloats images)
- Not pinning base image digests
- Running as root unnecessarily
- Using `ADD` instead of `COPY`

It runs in CI before the build step, so a Dockerfile lint failure fails fast without burning a full image build. Almost no junior DevOps candidates lint their Dockerfiles — it's a small addition that signals attention to image security and build reproducibility.
