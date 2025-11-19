#!/usr/bin/env bash
# Context Bus Interface - Multi-backend support
# Provides unified API for event publishing and key-value storage
set -euo pipefail

# Configuration
ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SKILL_DIR="${ROOT}/.claude/skills/devops-knowledge-base"
BUS_CFG="${BUS_CFG:-${SKILL_DIR}/templates/bus.config.yaml}"
BACKEND="${BUS_BACKEND:-json}"

# Resolve paths from config (requires yq)
get_config() {
  local key="$1"
  local default="${2:-}"
  if command -v yq >/dev/null 2>&1; then
    yq -r ".${key} // \"${default}\"" "$BUS_CFG" 2>/dev/null | envsubst || echo "$default"
  else
    echo "$default"
  fi
}

JSON_PATH="$(get_config 'json.path' './.claude/bus/shared-context.jsonl')"
SQLITE_PATH="$(get_config 'sqlite.path' './.claude/bus/shared-context.db')"
REDIS_URL="$(get_config 'redis.url' 'redis://localhost:6379/0')"
REDIS_PREFIX="$(get_config 'redis.prefix' 'skill:')"
NEO4J_URI="$(get_config 'graph.uri' 'bolt://localhost:7687')"

# Ensure paths exist
mkdir -p "$(dirname "$JSON_PATH")" "$(dirname "$SQLITE_PATH")" 2>/dev/null || true
touch "$JSON_PATH" 2>/dev/null || true

# Utility: ISO timestamp
ts_now() { date -u +"%Y-%m-%dT%H:%M:%SZ"; }

# Utility: Mask secrets in payload
mask_secrets() {
  local payload="$1"
  echo "$payload" | sed -E 's/(password|token|secret|key)["\s:]+[^",}]+/\1":"***MASKED***"/gi'
}

# --- Event Publishing ---
publish_event() {
  local topic="$1"; shift
  local payload="$*"
  local source="${SKILL_SOURCE:-devops-knowledge-base}"
  local ts="$(ts_now)"
  local masked_payload="$(mask_secrets "$payload")"

  local evt
  evt="$(jq -cn \
    --arg t "$topic" \
    --arg ts "$ts" \
    --arg s "$source" \
    --argjson p "$masked_payload" \
    '{topic:$t, ts:$ts, source:$s, payload:$p}'
  )"

  case "$BACKEND" in
    json)
      echo "$evt" >> "$JSON_PATH"
      ;;
    sqlite)
      sqlite3 "$SQLITE_PATH" <<SQL
        CREATE TABLE IF NOT EXISTS events (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          ts TEXT,
          topic TEXT,
          payload TEXT,
          source TEXT
        );
        INSERT INTO events (ts, topic, payload, source) VALUES (
          '${ts}',
          '${topic}',
          '$(printf "%s" "$masked_payload" | jq -c .)',
          '${source}'
        );
SQL
      ;;
    redis)
      if command -v redis-cli >/dev/null 2>&1; then
        redis-cli -u "$REDIS_URL" PUBLISH "${REDIS_PREFIX}${topic}" "$evt" >/dev/null
        redis-cli -u "$REDIS_URL" LPUSH "${REDIS_PREFIX}events" "$evt" >/dev/null
        redis-cli -u "$REDIS_URL" LTRIM "${REDIS_PREFIX}events" 0 9999 >/dev/null
      else
        echo "[WARN] redis-cli not found, falling back to json" >&2
        echo "$evt" >> "$JSON_PATH"
      fi
      ;;
    graph)
      # Neo4j implementation would require cypher-shell
      echo "[WARN] Neo4j backend not fully implemented, falling back to json" >&2
      echo "$evt" >> "$JSON_PATH"
      ;;
    *)
      echo "[ERROR] Unknown backend: $BACKEND" >&2
      exit 1
      ;;
  esac
}

# --- Read Events ---
read_events() {
  local topic="${1:-}"
  local limit="${2:-100}"

  case "$BACKEND" in
    json)
      if [ -n "$topic" ]; then
        jq -c "select(.topic==\"$topic\")" "$JSON_PATH" | tail -n "$limit"
      else
        tail -n "$limit" "$JSON_PATH"
      fi
      ;;
    sqlite)
      local where=""
      [ -n "$topic" ] && where="WHERE topic='$topic'"
      sqlite3 "$SQLITE_PATH" \
        "SELECT json_object('topic', topic, 'ts', ts, 'source', source, 'payload', payload)
         FROM events $where
         ORDER BY id DESC
         LIMIT $limit;"
      ;;
    redis)
      redis-cli -u "$REDIS_URL" LRANGE "${REDIS_PREFIX}events" 0 "$((limit-1))" 2>/dev/null || echo "[]"
      ;;
    *)
      echo "[]"
      ;;
  esac
}

# --- Key-Value Storage ---
get_kv() {
  local key="$1"

  case "$BACKEND" in
    json)
      jq -c "select(.topic==\"kv.set\" and .payload.key==\"$key\")" "$JSON_PATH" \
        | tail -n1 \
        | jq -r '.payload.value // empty'
      ;;
    sqlite)
      sqlite3 "$SQLITE_PATH" \
        "CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT, updated_at TEXT);
         SELECT v FROM kv WHERE k='$key' LIMIT 1;" 2>/dev/null || true
      ;;
    redis)
      redis-cli -u "$REDIS_URL" GET "${REDIS_PREFIX}kv:$key" 2>/dev/null || true
      ;;
    *)
      echo ""
      ;;
  esac
}

put_kv() {
  local key="$1"
  local value="$2"
  local ts="$(ts_now)"

  case "$BACKEND" in
    json)
      local evt
      evt="$(jq -cn \
        --arg ts "$ts" \
        --arg k "$key" \
        --arg v "$value" \
        '{topic:"kv.set", ts:$ts, payload:{key:$k, value:$v}}'
      )"
      echo "$evt" >> "$JSON_PATH"
      ;;
    sqlite)
      sqlite3 "$SQLITE_PATH" <<SQL
        CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT, updated_at TEXT);
        INSERT INTO kv (k, v, updated_at) VALUES ('$key', '$value', '$ts')
        ON CONFLICT(k) DO UPDATE SET v=excluded.v, updated_at=excluded.updated_at;
SQL
      ;;
    redis)
      redis-cli -u "$REDIS_URL" SET "${REDIS_PREFIX}kv:$key" "$value" >/dev/null
      ;;
    *)
      ;;
  esac
}

# --- CLI Interface ---
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
  case "${1:-help}" in
    publish)
      shift
      publish_event "$@"
      ;;
    read)
      shift
      read_events "$@"
      ;;
    get)
      get_kv "$2"
      ;;
    put)
      put_kv "$2" "$3"
      ;;
    test)
      echo "Testing bus interface..."
      publish_event "test.ping" '{"message":"hello","timestamp":"'$(ts_now)'"}'
      echo "Published test event"
      put_kv "test_key" "test_value"
      echo "Stored test KV: test_key=test_value"
      result="$(get_kv "test_key")"
      echo "Retrieved: $result"
      [ "$result" = "test_value" ] && echo "✓ Bus test passed" || echo "✗ Bus test failed"
      ;;
    *)
      cat <<HELP
Context Bus Interface - Usage:

  source bus.sh              # Load functions in current shell

  publish_event <topic> <json_payload>
  read_events [topic] [limit]
  get_kv <key>
  put_kv <key> <value>

  ./bus.sh publish <topic> <json>
  ./bus.sh read [topic] [limit]
  ./bus.sh get <key>
  ./bus.sh put <key> <value>
  ./bus.sh test

Environment:
  BUS_BACKEND=json|sqlite|redis|graph (default: json)
  BUS_CFG=/path/to/bus.config.yaml

Current backend: $BACKEND
HELP
      ;;
  esac
fi
