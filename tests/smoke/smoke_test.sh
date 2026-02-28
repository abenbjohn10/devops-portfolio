#!/usr/bin/env bash
# smoke_test.sh — curl-based post-deploy smoke tests against a running cluster
# Usage: ./tests/smoke/smoke_test.sh [BASE_URL]
set -euo pipefail

BASE_URL="${1:-http://taskmanager.local}"
API="${BASE_URL}/api"
PASS=0; FAIL=0

GREEN='\033[0;32m'; RED='\033[0;31m'; YELLOW='\033[1;33m'; NC='\033[0m'

pass() { echo -e "${GREEN}[PASS]${NC} $*"; PASS=$((PASS+1)); }
fail() { echo -e "${RED}[FAIL]${NC} $*"; FAIL=$((FAIL+1)); }
info() { echo -e "${YELLOW}[INFO]${NC} $*"; }

assert_status() {
  local desc="$1"; local url="$2"; local expected="$3"
  local actual
  actual=$(curl -sf -o /dev/null -w "%{http_code}" "$url" 2>/dev/null || echo "000")
  if [[ "$actual" == "$expected" ]]; then
    pass "${desc} → HTTP ${actual}"
  else
    fail "${desc} → expected HTTP ${expected}, got HTTP ${actual}"
  fi
}

assert_body_contains() {
  local desc="$1"; local url="$2"; local needle="$3"
  local body
  body=$(curl -sf "$url" 2>/dev/null || echo "")
  if echo "$body" | grep -q "$needle"; then
    pass "${desc} → body contains '${needle}'"
  else
    fail "${desc} → body does not contain '${needle}'"
  fi
}

info "Running smoke tests against ${BASE_URL}"
echo "──────────────────────────────────────────"

# ── Frontend ──────────────────────────────────────────────────────────────────
assert_status      "Frontend loads"              "${BASE_URL}/"          "200"
assert_body_contains "Frontend has title"        "${BASE_URL}/"          "TaskManager"

# ── Health probes ─────────────────────────────────────────────────────────────
assert_status      "Liveness probe /healthz"     "${API}/healthz"        "200"
assert_body_contains "Liveness returns ok"       "${API}/healthz"        '"ok"'
assert_status      "Readiness probe /readyz"     "${API}/readyz"         "200"
assert_body_contains "Readiness returns ready"   "${API}/readyz"         '"ready"'

# ── Metrics ───────────────────────────────────────────────────────────────────
assert_status      "Metrics endpoint /metrics"   "${API}/metrics"        "200"
assert_body_contains "Metrics has http_requests" "${API}/metrics"        "http_requests_total"

# ── CRUD operations ───────────────────────────────────────────────────────────
info "Testing task CRUD..."

# Create
TASK_RESPONSE=$(curl -sf -X POST "${API}/tasks/" \
  -H "Content-Type: application/json" \
  -d '{"title":"Smoke test task","description":"Created by smoke test","completed":false}')

if echo "$TASK_RESPONSE" | grep -q '"id"'; then
  TASK_ID=$(echo "$TASK_RESPONSE" | python3 -c "import json,sys; print(json.load(sys.stdin)['id'])")
  pass "POST /tasks/ → created task #${TASK_ID}"
else
  fail "POST /tasks/ → unexpected response: ${TASK_RESPONSE}"
  TASK_ID=""
fi

if [[ -n "$TASK_ID" ]]; then
  # Read
  assert_status      "GET /tasks/${TASK_ID}"         "${API}/tasks/${TASK_ID}"   "200"
  assert_body_contains "Task has correct title"       "${API}/tasks/${TASK_ID}"   "Smoke test task"

  # Update
  UPDATE_RESPONSE=$(curl -sf -X PUT "${API}/tasks/${TASK_ID}" \
    -H "Content-Type: application/json" \
    -d '{"completed":true}')
  if echo "$UPDATE_RESPONSE" | grep -q '"completed": *true'; then
    pass "PUT /tasks/${TASK_ID} → completed=true"
  else
    fail "PUT /tasks/${TASK_ID} → update failed"
  fi

  # Delete
  DELETE_STATUS=$(curl -sf -o /dev/null -w "%{http_code}" -X DELETE "${API}/tasks/${TASK_ID}" 2>/dev/null || echo "000")
  if [[ "$DELETE_STATUS" == "204" ]]; then
    pass "DELETE /tasks/${TASK_ID} → HTTP 204"
  else
    fail "DELETE /tasks/${TASK_ID} → expected 204, got ${DELETE_STATUS}"
  fi

  # Verify deleted
  assert_status "GET deleted task returns 404" "${API}/tasks/${TASK_ID}" "404"
fi

# ── 404 handling ──────────────────────────────────────────────────────────────
assert_status "GET /tasks/99999 returns 404" "${API}/tasks/99999" "404"

echo "──────────────────────────────────────────"
echo -e "Results: ${GREEN}${PASS} passed${NC}, ${RED}${FAIL} failed${NC}"

if [[ $FAIL -gt 0 ]]; then
  exit 1
fi
