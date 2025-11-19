#!/usr/bin/env bash
# Self-Test Script
# Validates skill functionality and dependencies
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"
FAST="${FAST:-0}"

source "$SKILL_DIR/scripts/bus.sh"

echo "=== Skill Self-Test ==="
echo "Mode: $([ "$FAST" = "1" ] && echo "FAST" || echo "FULL")"
echo "Backend: $BACKEND"
echo ""

TESTS_PASSED=0
TESTS_FAILED=0

# Helper functions
test_start() {
  echo -n "Testing $1... "
}

test_pass() {
  echo "✓ PASS"
  TESTS_PASSED=$((TESTS_PASSED + 1))
}

test_fail() {
  echo "✗ FAIL: $1"
  TESTS_FAILED=$((TESTS_FAILED + 1))
}

# Test 1: Basic tools
test_start "required tools"
MISSING=()
for tool in bash jq git find grep; do
  command -v "$tool" >/dev/null 2>&1 || MISSING+=("$tool")
done
if [ ${#MISSING[@]} -eq 0 ]; then
  test_pass
else
  test_fail "missing tools: ${MISSING[*]}"
fi

# Test 2: Bus interface - publish/read
test_start "bus event publishing"
TEST_TOPIC="test.selftest.$(date +%s)"
TEST_PAYLOAD='{"test":"self-test","value":42}'
if publish_event "$TEST_TOPIC" "$TEST_PAYLOAD" 2>/dev/null; then
  # Verify event was stored
  RESULT=$(read_events "$TEST_TOPIC" 1 2>/dev/null | tail -1)
  if echo "$RESULT" | jq -e ".topic==\"$TEST_TOPIC\"" >/dev/null 2>&1; then
    test_pass
  else
    test_fail "event not found after publishing"
  fi
else
  test_fail "failed to publish event"
fi

# Test 3: Key-value storage
test_start "bus key-value storage"
TEST_KEY="test_key_$(date +%s)"
TEST_VALUE="test_value_42"
if put_kv "$TEST_KEY" "$TEST_VALUE" 2>/dev/null; then
  RETRIEVED=$(get_kv "$TEST_KEY" 2>/dev/null)
  if [ "$RETRIEVED" = "$TEST_VALUE" ]; then
    test_pass
  else
    test_fail "retrieved value '$RETRIEVED' != expected '$TEST_VALUE'"
  fi
else
  test_fail "failed to store key-value"
fi

# Test 4: File structure
test_start "skill file structure"
STRUCTURE_OK=true
for file in skill.yaml README.md templates/bus.config.yaml scripts/bus.sh scripts/skill-run.sh; do
  [ -f "$SKILL_DIR/$file" ] || STRUCTURE_OK=false
done
if $STRUCTURE_OK; then
  test_pass
else
  test_fail "some skill files are missing"
fi

# Test 5: YAML config parsing
test_start "YAML config parsing"
if command -v yq >/dev/null 2>&1; then
  BACKEND_FROM_CFG=$(yq -r '.backend' "$SKILL_DIR/templates/bus.config.yaml" 2>/dev/null)
  if [ -n "$BACKEND_FROM_CFG" ]; then
    test_pass
  else
    test_fail "could not parse bus.config.yaml"
  fi
else
  echo "⊘ SKIP (yq not installed)"
fi

# Test 6: Repository structure (only in FULL mode)
if [ "$FAST" != "1" ]; then
  test_start "repository resources structure"
  if [ -d "$ROOT/resources" ] && [ -d "$ROOT/images" ]; then
    test_pass
  else
    test_fail "expected resources/ and images/ directories"
  fi

  test_start "README files exist"
  README_OK=true
  for readme in README.md azure-README.md devops-README.md cheatsheet-README.md; do
    [ -f "$ROOT/$readme" ] || README_OK=false
  done
  if $README_OK; then
    test_pass
  else
    test_fail "some README files are missing"
  fi
fi

# Test 7: Script executability
test_start "script permissions"
EXEC_OK=true
for script in "$SKILL_DIR"/scripts/*.sh; do
  [ -x "$script" ] || EXEC_OK=false
done
if $EXEC_OK; then
  test_pass
else
  test_fail "some scripts are not executable"
fi

# Summary
echo ""
echo "=== Test Summary ==="
echo "Passed: $TESTS_PASSED"
echo "Failed: $TESTS_FAILED"
echo "Total:  $((TESTS_PASSED + TESTS_FAILED))"

if [ $TESTS_FAILED -eq 0 ]; then
  echo "✅ All tests passed!"
  exit 0
else
  echo "❌ Some tests failed"
  exit 1
fi
