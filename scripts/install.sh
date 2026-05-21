#!/usr/bin/env bash
set -euo pipefail

SKILL_NAME="lucid-dreaming"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CLAUDE_HOME="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
CLAUDE_SKILLS_DIR="${CLAUDE_SKILLS_DIR:-$CLAUDE_HOME/skills}"
INSTALL_DIR="$CLAUDE_SKILLS_DIR/$SKILL_NAME"
SETTINGS_FILE="$CLAUDE_HOME/settings.json"
BASH_BIN="$(command -v bash || true)"

reject_unsafe_path() {
  case "$1" in
    *$'\n'*|*$'\r'*)
      echo "Refusing unsafe path with newline: $1" >&2
      exit 2
      ;;
  esac
}

install_skill() {
  # Legacy installer: copies SKILL.md and scripts/ into ~/.claude/skills/lucid-dreaming/.
  # The plugin layout stores SKILL.md under skills/lucid-dreaming/SKILL.md (not at root),
  # so this installer reads from that nested path. Prefer `claude plugin install <repo>`
  # over this script — see the README for the canonical install path.
  reject_unsafe_path "$INSTALL_DIR"
  mkdir -p "$INSTALL_DIR/scripts"

  local nested_skill="$SKILL_ROOT/skills/lucid-dreaming/SKILL.md"
  local flat_skill="$SKILL_ROOT/SKILL.md"
  if [[ -f "$nested_skill" ]]; then
    cp "$nested_skill" "$INSTALL_DIR/SKILL.md"
  elif [[ -f "$flat_skill" ]]; then
    cp "$flat_skill" "$INSTALL_DIR/SKILL.md"
  else
    echo "Cannot locate SKILL.md under $SKILL_ROOT (checked skills/lucid-dreaming/SKILL.md and SKILL.md at root)" >&2
    exit 2
  fi

  for dir in scripts agents references assets; do
    if [[ -d "$SKILL_ROOT/$dir" ]]; then
      rm -rf "$INSTALL_DIR/$dir"
      mkdir -p "$INSTALL_DIR/$dir"
      cp -R "$SKILL_ROOT/$dir/." "$INSTALL_DIR/$dir/"
    fi
  done

  chmod +x "$INSTALL_DIR/scripts/"*.sh
  printf 'Installed %s to %s\n' "$SKILL_NAME" "$INSTALL_DIR"
}

install_hook() {
  if [[ -z "$BASH_BIN" ]]; then
    echo "bash was not found in PATH; cannot install command hook" >&2
    exit 2
  fi
  reject_unsafe_path "$SETTINGS_FILE"
  mkdir -p "$CLAUDE_HOME"
  local hook_script
  hook_script="$(cd "$INSTALL_DIR" && pwd)/scripts/memory-review-hook.sh"
  python3 - "$SETTINGS_FILE" "$hook_script" "$BASH_BIN" <<'PY'
import json
import os
import shlex
import sys

settings_file, hook_script, bash_bin = sys.argv[1:4]
if os.path.exists(settings_file):
    with open(settings_file, encoding="utf-8") as f:
        data = json.load(f)
else:
    data = {}

hooks = data.setdefault("hooks", {})
stop = hooks.setdefault("Stop", [])
command = f"{shlex.quote(bash_bin)} {shlex.quote(hook_script)}"
marker = f"lucid-dreaming:{hook_script}"
entry = {
    "hooks": [
        {
            "type": "command",
            "command": command,
            "lucidDreamingHook": marker,
            "timeout": 30,
        }
    ]
}

already = False
new_stop = []
for group in stop:
    kept = []
    for hook in group.get("hooks", []):
        value = hook.get("lucidDreamingHook")
        if isinstance(value, str) and value.startswith("lucid-dreaming:") and value != marker:
            continue
        if hook.get("lucidDreamingHook") == marker:
            already = True
        kept.append(hook)
    if kept:
        group["hooks"] = kept
        new_stop.append(group)

hooks["Stop"] = new_stop

if not already:
    hooks["Stop"].append(entry)

with open(settings_file, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
    f.write("\n")

print("Hook already present" if already else f"Installed Stop hook in {settings_file}")
PY
  echo "Review the lucid-dreaming Stop hook in your Claude Code settings and trust it before expecting it to run."
}

uninstall() {
  reject_unsafe_path "$INSTALL_DIR"
  case "$INSTALL_DIR" in
    */lucid-dreaming) ;;
    *)
      echo "Refusing to remove unexpected install directory: $INSTALL_DIR" >&2
      exit 2
      ;;
  esac

  rm -rf "$INSTALL_DIR"
  if [[ -f "$SETTINGS_FILE" ]]; then
    python3 - "$SETTINGS_FILE" <<'PY'
import json
import sys

settings_file = sys.argv[1]
with open(settings_file, encoding="utf-8") as f:
    data = json.load(f)

stop = data.get("hooks", {}).get("Stop", [])
new_stop = []
for group in stop:
    kept = [
        hook for hook in group.get("hooks", [])
        if not (
            isinstance(hook.get("lucidDreamingHook"), str)
            and hook.get("lucidDreamingHook").startswith("lucid-dreaming:")
        )
    ]
    if kept:
        group["hooks"] = kept
        new_stop.append(group)

if "hooks" in data:
    if new_stop:
        data["hooks"]["Stop"] = new_stop
    else:
        data["hooks"].pop("Stop", None)
    if not data["hooks"]:
        data.pop("hooks", None)

with open(settings_file, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
PY
  fi
  printf 'Removed %s from %s\n' "$SKILL_NAME" "$INSTALL_DIR"
}

case "${1:-}" in
  --hook)
    install_skill
    install_hook
    ;;
  --uninstall)
    uninstall
    ;;
  "")
    install_skill
    ;;
  *)
    echo "Usage: bash install.sh [--hook|--uninstall]" >&2
    exit 2
    ;;
esac
