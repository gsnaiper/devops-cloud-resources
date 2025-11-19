#!/usr/bin/env bash
# Post-skill-run hook: Emit performance metrics
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"

# Source bus for event publishing
source "$SKILL_DIR/scripts/bus.sh"

TASK="${1:-unknown}"

# Collect metrics
METRICS=$(cat <<JSON
{
  "task": "$TASK",
  "timestamp": "$(ts_now)",
  "system": {
    "hostname": "$(hostname)",
    "user": "$(whoami)",
    "load_avg": "$(uptime | awk -F'load average:' '{print $2}' | xargs)"
  },
  "git": {
    "branch": "$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo 'unknown')",
    "commit": "$(git rev-parse --short HEAD 2>/dev/null || echo 'unknown')"
  },
  "bus_backend": "${BUS_BACKEND:-json}"
}
JSON
)

# Store in bus
put_kv "last_metrics" "$METRICS"

# Publish event
publish_event "metrics.collected" "$METRICS"

echo "[Hook] Metrics emitted for task: $TASK"
