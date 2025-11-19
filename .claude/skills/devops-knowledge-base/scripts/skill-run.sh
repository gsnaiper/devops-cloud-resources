#!/usr/bin/env bash
# DevOps Knowledge Base - Main Skill Runner
# Manages documentation, indexing, search, and link validation
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"
SKILL_ID="devops-knowledge-base"

# Load bus interface
source "$SKILL_DIR/scripts/bus.sh"

# Configuration
FAST="${FAST:-0}"
VERBOSE="${VERBOSE:-0}"

# Logging
log() {
  local level="$1"; shift
  local msg="$*"
  local ts="$(date -u +"%Y-%m-%d %H:%M:%S")"
  echo "[$ts] [$level] $msg"
}

log_info() { log "INFO" "$@"; }
log_warn() { log "WARN" "$@"; }
log_error() { log "ERROR" "$@"; }

# Task: Index all documentation
task_index() {
  log_info "Starting documentation indexing..."

  local index_file="$ROOT/context/docs/index.json"
  mkdir -p "$(dirname "$index_file")"

  local resources_count=0
  local files=()

  # Find all PDF and MD files in resources
  while IFS= read -r -d '' file; do
    files+=("$file")
    resources_count=$((resources_count + 1))
  done < <(find "$ROOT/resources" -type f \( -name "*.pdf" -o -name "*.md" \) -print0 2>/dev/null)

  log_info "Found $resources_count resource files"

  # Build index JSON
  local index_json="{"
  index_json+="\"generated_at\":\"$(ts_now)\","
  index_json+="\"total_files\":$resources_count,"
  index_json+="\"categories\":{"

  # Categorize by directory
  for category in aws azure gcp devops cheatsheets Agu_2024; do
    if [ -d "$ROOT/resources/$category" ]; then
      local cat_count=$(find "$ROOT/resources/$category" -type f \( -name "*.pdf" -o -name "*.md" \) | wc -l)
      index_json+="\"$category\":$cat_count,"
    fi
  done
  index_json="${index_json%,}"  # remove trailing comma
  index_json+="}}"

  echo "$index_json" | jq '.' > "$index_file"
  log_info "Index saved to: $index_file"

  # Publish event
  publish_event "${SKILL_ID}.index.updated" "{\"file\":\"$index_file\",\"count\":$resources_count}"

  echo "$index_file"
}

# Task: Search documentation
task_search() {
  local query="$1"
  log_info "Searching for: $query"

  local results=()
  local count=0

  # Search in README files
  while IFS= read -r line; do
    results+=("$line")
    count=$((count + 1))
  done < <(grep -r -i "$query" "$ROOT"/*.md 2>/dev/null | head -50)

  # Search in resources directory (filenames)
  while IFS= read -r file; do
    results+=("RESOURCE: $file")
    count=$((count + 1))
  done < <(find "$ROOT/resources" -type f -iname "*${query}*" 2>/dev/null | head -20)

  log_info "Found $count results"

  if [ $count -eq 0 ]; then
    echo "No results found for: $query"
    return 1
  fi

  # Display results
  printf "%s\n" "${results[@]}"

  # Publish event
  publish_event "${SKILL_ID}.search.completed" "{\"query\":\"$query\",\"results\":$count}"
}

# Task: Validate links in README files
task_validate_links() {
  log_info "Validating links in documentation..."

  local broken=0
  local checked=0
  local timeout="${LINK_CHECK_TIMEOUT:-10}"

  if [ "${LINK_CHECK_ENABLED:-true}" != "true" ]; then
    log_warn "Link checking disabled via config"
    return 0
  fi

  # Find all README files
  for readme in "$ROOT"/*.md; do
    [ -f "$readme" ] || continue
    log_info "Checking $(basename "$readme")..."

    # Extract links (markdown format [text](url))
    while IFS= read -r link; do
      checked=$((checked + 1))

      # Skip local file paths
      if [[ "$link" =~ ^(http|https):// ]]; then
        if [ "$FAST" = "1" ]; then
          log_info "  SKIP (fast mode): $link"
        else
          # Check if URL is accessible (HEAD request)
          if timeout "$timeout" curl -sf -I "$link" >/dev/null 2>&1; then
            log_info "  ✓ OK: $link"
          else
            log_warn "  ✗ BROKEN: $link"
            broken=$((broken + 1))
          fi
        fi
      fi
    done < <(grep -oP '\]\(\K[^)]+' "$readme" 2>/dev/null || true)
  done

  log_info "Links checked: $checked, broken: $broken"

  # Publish event
  publish_event "${SKILL_ID}.links.validated" "{\"checked\":$checked,\"broken\":$broken}"

  [ $broken -eq 0 ] && return 0 || return 1
}

# Task: Update documentation stats
task_stats() {
  log_info "Generating documentation statistics..."

  local stats_file="$ROOT/context/docs/stats.json"
  mkdir -p "$(dirname "$stats_file")"

  # Count files by type
  local pdf_count=$(find "$ROOT/resources" -type f -name "*.pdf" 2>/dev/null | wc -l)
  local md_count=$(find "$ROOT" -type f -name "*.md" -not -path "*/.git/*" 2>/dev/null | wc -l)
  local img_count=$(find "$ROOT/images" -type f 2>/dev/null | wc -l)
  local total_size=$(du -sh "$ROOT/resources" 2>/dev/null | cut -f1)

  # Categories breakdown
  local aws_count=$(find "$ROOT/resources/aws" -type f -name "*.pdf" 2>/dev/null | wc -l)
  local azure_count=$(find "$ROOT/resources/azure" -type f -name "*.pdf" 2>/dev/null | wc -l)
  local gcp_count=$(find "$ROOT/resources/gcp" -type f -name "*.pdf" 2>/dev/null | wc -l)
  local devops_count=$(find "$ROOT/resources/devops" -type f -name "*.pdf" 2>/dev/null | wc -l)
  local cheat_count=$(find "$ROOT/resources/cheatsheets" -type f 2>/dev/null | wc -l)

  # Build stats JSON
  cat > "$stats_file" <<JSON
{
  "generated_at": "$(ts_now)",
  "files": {
    "pdf": $pdf_count,
    "markdown": $md_count,
    "images": $img_count
  },
  "categories": {
    "aws": $aws_count,
    "azure": $azure_count,
    "gcp": $gcp_count,
    "devops": $devops_count,
    "cheatsheets": $cheat_count
  },
  "total_size": "$total_size"
}
JSON

  log_info "Statistics saved to: $stats_file"
  cat "$stats_file" | jq '.'

  # Publish event
  publish_event "${SKILL_ID}.stats.updated" "$(cat "$stats_file")"
}

# Task: Run micro-agents in parallel
task_agents() {
  log_info "Launching micro-agents..."

  if [ -x "$SKILL_DIR/scripts/agents-runner.sh" ]; then
    bash "$SKILL_DIR/scripts/agents-runner.sh"
  else
    log_warn "agents-runner.sh not found or not executable"
  fi
}

# Main task router
TASK="${1:-help}"
shift || true

case "$TASK" in
  index)
    task_index
    ;;
  search)
    [ -z "${1:-}" ] && { log_error "Usage: skill-run.sh search <query>"; exit 1; }
    task_search "$@"
    ;;
  validate-links|links)
    task_validate_links
    ;;
  stats)
    task_stats
    ;;
  agents)
    task_agents
    ;;
  all)
    log_info "Running all tasks..."
    task_index
    task_stats
    [ "$FAST" != "1" ] && task_validate_links || log_info "Skipping link validation (FAST=1)"
    ;;
  help|*)
    cat <<HELP
DevOps Knowledge Base Skill - Usage:

  bash skill-run.sh <task> [args]

Tasks:
  index             - Index all documentation and resources
  search <query>    - Search for documents matching query
  validate-links    - Check for broken links in README files
  stats             - Generate documentation statistics
  agents            - Launch parallel micro-agents
  all               - Run all tasks (index, stats, validate)
  help              - Show this help

Environment:
  FAST=1            - Skip slow checks (link validation)
  VERBOSE=1         - Enable verbose logging
  BUS_BACKEND=...   - Set context bus backend (json|sqlite|redis|graph)

Examples:
  bash skill-run.sh index
  bash skill-run.sh search kubernetes
  FAST=1 bash skill-run.sh all
HELP
    ;;
esac

# Post-execution hooks
if [ "$TASK" != "help" ]; then
  log_info "Running post-execution hooks..."
  shopt -s nullglob 2>/dev/null || true
  for hook in "$SKILL_DIR/hooks/post-skill-run.d/"*.sh; do
    [ -x "$hook" ] || continue
    log_info "  Executing $(basename "$hook")..."
    ( timeout 15s bash "$hook" "$TASK" ) 2>&1 || log_warn "  Hook failed or timed out: $(basename "$hook")"
  done

  log_info "Skill execution completed: $TASK"
  publish_event "${SKILL_ID}.task.completed" "{\"task\":\"$TASK\",\"status\":\"success\"}"
fi
