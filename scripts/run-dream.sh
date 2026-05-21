#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_HOME="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
CLAUDE_BIN="${CLAUDE_BIN:-}"
OUTPUT_DIR="${LUCID_DREAM_OUTPUT_DIR:-$CLAUDE_HOME/memory/lucid-dreaming/runs}"

prompt_args=()
claude_args=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --)
      shift
      claude_args+=("$@")
      break
      ;;
    *)
      prompt_args+=("$1")
      shift
      ;;
  esac
done

if [[ -z "$CLAUDE_BIN" ]]; then
  CLAUDE_BIN="$(command -v claude || true)"
fi

mkdir -p "$OUTPUT_DIR"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
prompt_file="$OUTPUT_DIR/$timestamp-dream-prompt.md"
final_file="$OUTPUT_DIR/$timestamp-dream-report.md"

bash "$SCRIPT_DIR/dream-prompt.sh" "${prompt_args[@]}" >"$prompt_file"

if [[ -z "$CLAUDE_BIN" ]] || { [[ ! -x "$CLAUDE_BIN" ]] && ! command -v "$CLAUDE_BIN" >/dev/null 2>&1; }; then
  echo "claude executable not found; prompt written to $prompt_file" >&2
  exit 2
fi

"$CLAUDE_BIN" -p "$(cat "$prompt_file")" "${claude_args[@]}" >"$final_file"
echo "Dream report written to $final_file"
