#!/usr/bin/env bash
# Agent: Link Checker
# Validates external links in documentation
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"
AGENT_NAME="link-checker"

source "$SKILL_DIR/scripts/bus.sh"

echo "[$AGENT_NAME] Starting..."

TIMEOUT="${LINK_CHECK_TIMEOUT:-10}"
FAST="${FAST:-0}"

check_links() {
  local file="$1"
  local broken=()
  local ok=()

  # Extract URLs from markdown links
  while IFS= read -r url; do
    # Skip local paths
    [[ "$url" =~ ^(http|https):// ]] || continue

    if [ "$FAST" = "1" ]; then
      # In fast mode, skip actual checking
      ok+=("$url")
    else
      # Check URL with HEAD request
      if timeout "$TIMEOUT" curl -sf -I "$url" >/dev/null 2>&1; then
        ok+=("$url")
      else
        broken+=("$url")
      fi
    fi
  done < <(grep -oP '\]\(\K[^)]+' "$file" 2>/dev/null || true)

  local ok_json="[]"
  [ ${#ok[@]} -gt 0 ] && ok_json="$(printf '%s\n' "${ok[@]}" | jq -R . | jq -s .)"

  local broken_json="[]"
  [ ${#broken[@]} -gt 0 ] && broken_json="$(printf '%s\n' "${broken[@]}" | jq -R . | jq -s .)"

  echo "{\"file\":\"$file\",\"ok\":$ok_json,\"broken\":$broken_json}"
}

# Process all README files
results=()
for readme in "$ROOT"/*.md; do
  [ -f "$readme" ] || continue
  result=$(check_links "$readme")
  results+=("$result")
done

# Aggregate results
final_result=$(printf '%s\n' "${results[@]}" | jq -s \
  '{
    agent: "link-checker",
    timestamp: "'$(ts_now)'",
    files_checked: length,
    total_broken: ([.[].broken | length] | add),
    total_ok: ([.[].ok | length] | add),
    details: .
  }')

# Publish result
publish_event "devops-knowledge-base.results" "$final_result"

echo "[$AGENT_NAME] Completed: $(echo "$final_result" | jq -c '{files:.files_checked, broken:.total_broken, ok:.total_ok}')"
