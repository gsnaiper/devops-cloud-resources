#!/usr/bin/env bash
# Agent: Statistics Collector
# Collects comprehensive repository statistics
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"
AGENT_NAME="stats-collector"

source "$SKILL_DIR/scripts/bus.sh"

echo "[$AGENT_NAME] Starting..."

collect_stats() {
  local pdf_count=$(find "$ROOT/resources" -type f -name "*.pdf" 2>/dev/null | wc -l)
  local md_count=$(find "$ROOT" -type f -name "*.md" -not -path "*/.git/*" 2>/dev/null | wc -l)
  local img_count=$(find "$ROOT/images" -type f 2>/dev/null | wc -l)

  # Category breakdown
  local aws_count=$(find "$ROOT/resources/aws" -type f 2>/dev/null | wc -l)
  local azure_count=$(find "$ROOT/resources/azure" -type f 2>/dev/null | wc -l)
  local gcp_count=$(find "$ROOT/resources/gcp" -type f 2>/dev/null | wc -l)
  local devops_count=$(find "$ROOT/resources/devops" -type f 2>/dev/null | wc -l)
  local cheat_count=$(find "$ROOT/resources/cheatsheets" -type f 2>/dev/null | wc -l)
  local recent_count=$(find "$ROOT/resources/Agu_2024" -type f 2>/dev/null | wc -l)

  # Sizes
  local total_size=$(du -sh "$ROOT/resources" 2>/dev/null | cut -f1 || echo "0")
  local git_size=$(du -sh "$ROOT/.git" 2>/dev/null | cut -f1 || echo "0")

  # Git stats
  local commits=$(git rev-list --count HEAD 2>/dev/null || echo "0")
  local branches=$(git branch -a 2>/dev/null | wc -l)

  cat <<JSON
{
  "agent": "$AGENT_NAME",
  "timestamp": "$(ts_now)",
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
    "cheatsheets": $cheat_count,
    "recent": $recent_count
  },
  "sizes": {
    "resources": "$total_size",
    "git": "$git_size"
  },
  "git": {
    "commits": $commits,
    "branches": $branches,
    "branch": "$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo 'unknown')"
  }
}
JSON
}

# Collect stats
result=$(collect_stats)

# Publish result
publish_event "devops-knowledge-base.results" "$result"

echo "[$AGENT_NAME] Completed: $(echo "$result" | jq -c '.files')"
