#!/usr/bin/env bash
# Agent: Documentation Indexer
# Indexes all documentation files and builds searchable metadata
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"
AGENT_NAME="doc-indexer"

source "$SKILL_DIR/scripts/bus.sh"

echo "[$AGENT_NAME] Starting..."

# Index all PDF files
index_pdfs() {
  local count=0
  local results=()

  while IFS= read -r -d '' pdf; do
    local rel_path="${pdf#$ROOT/}"
    local size=$(stat -f%z "$pdf" 2>/dev/null || stat -c%s "$pdf" 2>/dev/null || echo "0")
    local name="$(basename "$pdf" .pdf)"

    results+=("{\"path\":\"$rel_path\",\"name\":\"$name\",\"size\":$size,\"type\":\"pdf\"}")
    count=$((count + 1))
  done < <(find "$ROOT/resources" -type f -name "*.pdf" -print0 2>/dev/null)

  echo "{\"indexed\":$count,\"files\":[$(IFS=,; echo "${results[*]}")],\"agent\":\"$AGENT_NAME\"}"
}

# Index markdown files
index_markdown() {
  local count=0
  local results=()

  while IFS= read -r md; do
    local rel_path="${md#$ROOT/}"
    local lines=$(wc -l < "$md" 2>/dev/null || echo "0")
    local name="$(basename "$md" .md)"

    results+=("{\"path\":\"$rel_path\",\"name\":\"$name\",\"lines\":$lines,\"type\":\"markdown\"}")
    count=$((count + 1))
  done < <(find "$ROOT" -type f -name "*.md" -not -path "*/.git/*" 2>/dev/null)

  echo "{\"indexed\":$count,\"files\":[$(IFS=,; echo "${results[*]}")],\"agent\":\"$AGENT_NAME\"}"
}

# Main indexing
pdf_result=$(index_pdfs)
md_result=$(index_markdown)

# Combine results
final_result=$(jq -n \
  --argjson pdf "$pdf_result" \
  --argjson md "$md_result" \
  '{
    agent: "doc-indexer",
    timestamp: "'$(ts_now)'",
    pdf: $pdf,
    markdown: $md
  }')

# Publish result
publish_event "devops-knowledge-base.results" "$final_result"

echo "[$AGENT_NAME] Completed: $(echo "$final_result" | jq -c '{pdf_count:.pdf.indexed, md_count:.markdown.indexed}')"
