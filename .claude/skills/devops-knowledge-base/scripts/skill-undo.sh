#!/usr/bin/env bash
# Skill Rollback/Undo Script
# Safely removes the skill and optionally reverts commits
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"
SKILL_ID="devops-knowledge-base"

echo "=== Skill Undo/Rollback ==="
echo "This will remove the skill: $SKILL_ID"
echo "Location: $SKILL_DIR"
echo ""

# Confirmation
read -p "Are you sure you want to remove this skill? (yes/no): " confirm
if [ "$confirm" != "yes" ]; then
  echo "Aborted."
  exit 0
fi

echo ""
echo "Removing skill files..."

# Remove skill directory
if [ -d "$SKILL_DIR" ]; then
  rm -rf "$SKILL_DIR"
  echo "✓ Removed: $SKILL_DIR"
else
  echo "○ Skill directory not found: $SKILL_DIR"
fi

# Remove generated context files
if [ -d "$ROOT/context" ]; then
  echo "Removing generated context files..."
  rm -f "$ROOT/context/docs/index.json"
  rm -f "$ROOT/context/docs/stats.json"
  rm -f "$ROOT/context/docs/INDEX.md"
  echo "✓ Cleaned context files"
fi

# Remove bus data
if [ -d "$ROOT/.claude/bus" ]; then
  echo "Removing bus data..."
  rm -rf "$ROOT/.claude/bus"
  echo "✓ Removed bus data"
fi

# Unstage git changes (if any)
if git diff --cached --quiet; then
  echo "○ No staged changes"
else
  echo "Unstaging changes..."
  git restore --staged . 2>/dev/null || true
  echo "✓ Unstaged changes"
fi

echo ""
echo "=== Skill Removed ==="
echo ""
echo "To completely revert commits (if you committed the skill):"
echo "  git log --oneline  # Find the commit SHA"
echo "  git reset --hard <SHA>"
echo "  git push --force-with-lease origin <branch>"
echo ""
echo "To reinstall the skill, re-run the master prompt."
