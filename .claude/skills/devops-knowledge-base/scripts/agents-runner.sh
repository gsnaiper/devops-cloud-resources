#!/usr/bin/env bash
# Micro-Agents Runner - Parallel execution with job queue
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"
SKILL_ID="devops-knowledge-base"

# Configuration
MAX_AGENTS="${AGENTS_MAX:-4}"
AGENTS_DIR="${SKILL_DIR}/agents"

# Source bus for job distribution
source "$SKILL_DIR/scripts/bus.sh"

echo "=== Micro-Agents Runner ==="
echo "Max parallel agents: $MAX_AGENTS"
echo "Agents directory: $AGENTS_DIR"
echo ""

# Discover available agents
AGENTS=()
if [ -d "$AGENTS_DIR" ]; then
  for agent in "$AGENTS_DIR"/agent.*.sh; do
    [ -x "$agent" ] && AGENTS+=("$agent")
  done
fi

if [ ${#AGENTS[@]} -eq 0 ]; then
  echo "No agents found in $AGENTS_DIR"
  exit 0
fi

echo "Found ${#AGENTS[@]} agents:"
printf "  - %s\n" "${AGENTS[@]}"
echo ""

# Function to run agent in background
run_agent() {
  local agent_script="$1"
  local agent_name="$(basename "$agent_script" .sh)"

  echo "[Runner] Starting agent: $agent_name"

  # Publish job start event
  publish_event "${SKILL_ID}.agent.started" "{\"agent\":\"$agent_name\"}"

  # Run agent (it should read jobs from bus and write results)
  bash "$agent_script" &
  local pid=$!

  echo "[Runner] Agent $agent_name started (PID: $pid)"
}

# Launch agents with concurrency control
active_count=0
for agent in "${AGENTS[@]}"; do
  # Wait if we've hit the max concurrent limit
  while [ "$active_count" -ge "$MAX_AGENTS" ]; do
    wait -n 2>/dev/null || true
    active_count=$((active_count - 1))
  done

  run_agent "$agent"
  active_count=$((active_count + 1))
done

# Wait for all agents to complete
echo ""
echo "[Runner] Waiting for all agents to complete..."
wait

echo ""
echo "=== All agents completed ==="

# Publish completion event
publish_event "${SKILL_ID}.agents.completed" "{\"count\":${#AGENTS[@]}}"

# Collect and display results
echo ""
echo "=== Agent Results ==="
read_events "${SKILL_ID}.results" 20 | jq -s '.' 2>/dev/null || echo "No results found"
