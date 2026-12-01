#!/usr/bin/env bash
# ==============================================================================
# ModelLink 24/7 Container & Resource Health Monitor (KITCH-STD-SLC-001 Pillar 5.5)
#
# Crontab setup (run every 5 minutes):
# */5 * * * * bash /home/github-runner/modelink-backend/scripts/monitor-health.sh >/dev/null 2>&1
# ==============================================================================

set -uo pipefail

CONTAINERS=("modellink_postgres" "modellink_backend" "modellink_nginx" "modellink_frontend")
ALERT_ENV_FILE="${ALERT_ENV_FILE:-$HOME/.modellink_alert.env}"
STATE_FILE="/tmp/modellink_alert_state.env"

CPU_WARN=70
CPU_CRIT=85
MEM_WARN=70
MEM_CRIT=85
PROC_WARN=150
PROC_CRIT=300

# Load secrets if available
if [[ -f "$ALERT_ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$ALERT_ENV_FILE"
fi

TELEGRAM_BOT_TOKEN="${TELEGRAM_BOT_TOKEN:-}"
TELEGRAM_CHAT_ID="${TELEGRAM_CHAT_ID:-}"
ALERT_WEBHOOK_URL="${ALERT_WEBHOOK_URL:-}"
HOST_LABEL="$(hostname -s 2>/dev/null || echo 'modellink-host')"

send_alert() {
  local message="$1"
  echo "[$(date -u '+%Y-%m-%dT%H:%M:%SZ')] $message"

  if [[ -n "$TELEGRAM_BOT_TOKEN" && -n "$TELEGRAM_CHAT_ID" ]]; then
    curl -fsS --max-time 10 -X POST \
      "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
      -d "chat_id=${TELEGRAM_CHAT_ID}" \
      --data-urlencode "text=${message}" >/dev/null 2>&1 || true
  fi

  if [[ -n "$ALERT_WEBHOOK_URL" ]]; then
    local escaped_msg
    escaped_msg="${message//\"/\\\"}"
    escaped_msg="${escaped_msg//$'\n'/\\n}"
    curl -fsS --max-time 10 -X POST \
      -H "Content-Type: application/json" \
      -d "{\"text\":\"${escaped_msg}\"}" \
      "$ALERT_WEBHOOK_URL" >/dev/null 2>&1 || true
  fi
}

# Handle dry-run / test flags
case "${1:-}" in
  --test-warning)
    send_alert "⚠️ WARNING [${HOST_LABEL}] (DRY-RUN): modellink_backend CPU usage at 76% (threshold > ${CPU_WARN}%)."
    exit 0
    ;;
  --test-critical)
    send_alert "🚨 CRITICAL [${HOST_LABEL}] (DRY-RUN): modellink_postgres is not running or unreachable."
    exit 0
    ;;
  --test-recovery)
    send_alert "✅ RECOVERY [${HOST_LABEL}] (DRY-RUN): All monitored containers returned to baseline."
    exit 0
    ;;
  "")
    ;;
  *)
    echo "Usage: $0 [--test-warning|--test-critical|--test-recovery]" >&2
    exit 1
    ;;
esac

# Load previous alert state
declare -A PREV_STATE
if [[ -f "$STATE_FILE" ]]; then
  while IFS='=' read -r k v; do
    [[ -n "$k" ]] && PREV_STATE["$k"]="$v"
  done < "$STATE_FILE"
fi

declare -A NEW_STATE

# Severity helper: OK=0, WARNING=1, CRITICAL=2
severity_rank() {
  case "$1" in
    CRITICAL) echo 2 ;;
    WARNING)  echo 1 ;;
    *)        echo 0 ;;
  esac
}

for container in "${CONTAINERS[@]}"; do
  status="OK"
  reasons=()

  running="$(docker inspect -f '{{.State.Running}}' "$container" 2>/dev/null || echo "missing")"
  if [[ "$running" != "true" ]]; then
    status="CRITICAL"
    reasons+=("state=${running}")
  else
    # CPU & Memory Usage
    stats_raw="$(docker stats "$container" --no-stream --format '{{.CPUPerc}} {{.MemPerc}}' 2>/dev/null || echo "0% 0%")"
    cpu_str="$(echo "$stats_raw" | awk '{print $1}' | tr -d '%')"
    mem_str="$(echo "$stats_raw" | awk '{print $2}' | tr -d '%')"
    cpu_int="${cpu_str%%.*}"
    mem_int="${mem_str%%.*}"
    cpu_int="${cpu_int:-0}"
    mem_int="${mem_int:-0}"

    if (( cpu_int > CPU_CRIT )); then
      status="CRITICAL"
      reasons+=("CPU=${cpu_str}%")
    elif (( cpu_int > CPU_WARN )); then
      [[ "$(severity_rank "$status")" -lt 1 ]] && status="WARNING"
      reasons+=("CPU=${cpu_str}%")
    fi

    if (( mem_int > MEM_CRIT )); then
      status="CRITICAL"
      reasons+=("MEM=${mem_str}%")
    elif (( mem_int > MEM_WARN )); then
      [[ "$(severity_rank "$status")" -lt 1 ]] && status="WARNING"
      reasons+=("MEM=${mem_str}%")
    fi

    # Process Count (subtract 1 for header line)
    proc_lines="$(docker top "$container" -eo pid 2>/dev/null | wc -l || echo 1)"
    proc_count=$(( proc_lines > 0 ? proc_lines - 1 : 0 ))
    if (( proc_count > PROC_CRIT )); then
      status="CRITICAL"
      reasons+=("PROCS=${proc_count}")
    elif (( proc_count > PROC_WARN )); then
      [[ "$(severity_rank "$status")" -lt 1 ]] && status="WARNING"
      reasons+=("PROCS=${proc_count}")
    fi
  fi

  NEW_STATE["$container"]="$status"
  prev="${PREV_STATE[$container]:-OK}"

  if [[ "$status" != "$prev" ]]; then
    if [[ "$status" == "OK" ]]; then
      send_alert "✅ RECOVERY [${HOST_LABEL}]: ${container} returned to baseline (was ${prev})."
    elif [[ "$status" == "WARNING" ]]; then
      send_alert "⚠️ WARNING [${HOST_LABEL}]: ${container} degraded (${reasons[*]})."
    else
      send_alert "🚨 CRITICAL [${HOST_LABEL}]: ${container} critical (${reasons[*]})."
    fi
  fi
done

# Persist current state
: > "$STATE_FILE"
for container in "${CONTAINERS[@]}"; do
  echo "${container}=${NEW_STATE[$container]}" >> "$STATE_FILE"
done
