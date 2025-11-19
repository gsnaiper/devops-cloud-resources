#!/usr/bin/env bash
# Environment Check Script
# Validates that all required tools and dependencies are available
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"

echo "=== Environment Check ==="
echo "Date: $(date -u +"%Y-%m-%d %H:%M:%S UTC")"
echo "Host: $(hostname)"
echo "User: $(whoami)"
echo "PWD: $PWD"
echo "Root: $ROOT"
echo ""

# Git info
echo "--- Git Information ---"
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "✓ Git repository detected"
  echo "  Branch: $(git rev-parse --abbrev-ref HEAD)"
  echo "  Commit: $(git rev-parse --short HEAD)"
  echo "  Remote: $(git remote get-url origin 2>/dev/null || echo 'none')"
else
  echo "✗ Not a git repository"
fi
echo ""

# Required tools check
echo "--- Required Tools ---"
MISSING=()
REQUIRED=("bash" "jq" "git" "find" "grep" "awk" "sed" "curl" "date")
OPTIONAL=("yq" "sqlite3" "redis-cli" "timeout" "flock" "parallel")

for tool in "${REQUIRED[@]}"; do
  if command -v "$tool" >/dev/null 2>&1; then
    version=$(
      case "$tool" in
        jq) jq --version 2>&1 | head -1 ;;
        git) git --version 2>&1 | head -1 ;;
        bash) bash --version 2>&1 | head -1 ;;
        *) echo "installed" ;;
      esac
    )
    echo "✓ $tool ($version)"
  else
    echo "✗ $tool - MISSING (required)"
    MISSING+=("$tool")
  fi
done

echo ""
echo "--- Optional Tools ---"
for tool in "${OPTIONAL[@]}"; do
  if command -v "$tool" >/dev/null 2>&1; then
    echo "✓ $tool"
  else
    echo "○ $tool - not installed (optional)"
  fi
done

echo ""

# Check file structure
echo "--- Skill File Structure ---"
check_file() {
  local path="$1"
  if [ -e "$path" ]; then
    echo "✓ $path"
  else
    echo "✗ $path - MISSING"
  fi
}

check_file "$SKILL_DIR/skill.yaml"
check_file "$SKILL_DIR/README.md"
check_file "$SKILL_DIR/templates/bus.config.yaml"
check_file "$SKILL_DIR/templates/skill.env.example"
check_file "$SKILL_DIR/scripts/bus.sh"
check_file "$SKILL_DIR/scripts/skill-run.sh"
check_file "$SKILL_DIR/scripts/self-test.sh"

echo ""

# Check permissions
echo "--- Script Permissions ---"
for script in "$SKILL_DIR"/scripts/*.sh; do
  if [ -x "$script" ]; then
    echo "✓ $(basename "$script") is executable"
  else
    echo "○ $(basename "$script") is not executable (will chmod +x if needed)"
  fi
done

echo ""

# Environment variables
echo "--- Environment Variables ---"
echo "BUS_BACKEND=${BUS_BACKEND:-json (default)}"
echo "AGENTS_MAX=${AGENTS_MAX:-4 (default)}"
echo "SKIP_HOOKS=${SKIP_HOOKS:-0 (default)}"
echo "FAST=${FAST:-0 (default)}"

echo ""

# Summary
if [ ${#MISSING[@]} -gt 0 ]; then
  echo "❌ Environment check FAILED"
  echo "Missing required tools: ${MISSING[*]}"
  exit 1
else
  echo "✅ Environment check PASSED"
  echo "All required tools are available"
  exit 0
fi
