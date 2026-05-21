#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP_ROOT="$(mktemp -d)"
export CLAUDE_CONFIG_DIR="$TMP_ROOT/.claude"

cleanup() {
  rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

mkdir -p "$CLAUDE_CONFIG_DIR/projects"
cat > "$CLAUDE_CONFIG_DIR/CLAUDE.md" <<'EOF'
# User Memory

- User prefers concise operational reports.
EOF

echo "Running syntax checks"
bash -n \
  "$SCRIPT_DIR/memory-review-due.sh" \
  "$SCRIPT_DIR/memory-review-hook.sh" \
  "$SCRIPT_DIR/mark-memory-review-complete.sh" \
  "$SCRIPT_DIR/dream-prompt.sh" \
  "$SCRIPT_DIR/run-dream.sh" \
  "$SCRIPT_DIR/install.sh"

echo "Checking autonomous dream prompt"
prompt_out="$(mktemp "$TMP_ROOT/lucid-dreaming-prompt.XXXXXX")"
bash "$SCRIPT_DIR/dream-prompt.sh" \
  --mode write \
  --store auto-memory \
  --scope claude-home \
  --max-topic-files 1 \
  --max-subagents 2 >"$prompt_out"

grep -q "autonomous dream mode" "$prompt_out"
grep -q "Mode: write" "$prompt_out"
grep -q "Store: auto-memory" "$prompt_out"
grep -q "Subagents must not edit files" "$prompt_out"
grep -q "main orchestrator is the only writer" "$prompt_out"
grep -q "dream_delta = candidate_score - current_score" "$prompt_out"
grep -q "Accuracy, Usefulness, Safety, Freshness, Conciseness, Evidence, Fit" "$prompt_out"

if bash "$SCRIPT_DIR/dream-prompt.sh" --mode unsafe >"$prompt_out" 2>&1; then
  cat "$prompt_out"
  echo "Expected invalid dream mode to fail" >&2
  exit 1
fi

if bash "$SCRIPT_DIR/dream-prompt.sh" --store nonsense >"$prompt_out" 2>&1; then
  cat "$prompt_out"
  echo "Expected invalid store to fail" >&2
  exit 1
fi

echo "Checking run-dream safe failure without claude"
dream_home="$TMP_ROOT/dream-home/.claude"
dream_out="$TMP_ROOT/dream-runs"
run_out="$(mktemp "$TMP_ROOT/lucid-dreaming-run.XXXXXX")"
mkdir -p "$dream_home"
if CLAUDE_CONFIG_DIR="$dream_home" \
  LUCID_DREAM_OUTPUT_DIR="$dream_out" \
  CLAUDE_BIN="$TMP_ROOT/missing-claude" \
  bash "$SCRIPT_DIR/run-dream.sh" --mode report-only >"$run_out" 2>&1; then
  cat "$run_out"
  echo "Expected run-dream to fail when claude executable is absent" >&2
  exit 1
fi

prompt_count="$(find "$dream_out" -type f -name '*-dream-prompt.md' | wc -l | tr -d ' ')"
report_count="$(find "$dream_out" -type f -name '*-dream-report.md' | wc -l | tr -d ' ')"
if [[ "$prompt_count" != "1" ]]; then
  find "$dream_out" -maxdepth 1 -type f
  echo "Expected exactly one generated dream prompt" >&2
  exit 1
fi
if [[ "$report_count" != "0" ]]; then
  find "$dream_out" -maxdepth 1 -type f
  echo "Expected no final report when claude is absent" >&2
  exit 1
fi
grep -q "Mode: report-only" "$dream_out"/*-dream-prompt.md

echo "Checking first-run condition"
test_out="$(mktemp "$TMP_ROOT/lucid-dreaming-test.XXXXXX")"
hook_out="$(mktemp "$TMP_ROOT/lucid-dreaming-hook.XXXXXX")"

if ! bash "$SCRIPT_DIR/memory-review-due.sh" >"$test_out"; then
  cat "$test_out"
  echo "Expected first run to be due" >&2
  exit 1
fi

echo "Checking interval suppression"
state_dir="$CLAUDE_CONFIG_DIR/memory/lucid-dreaming"
mkdir -p "$state_dir"
date +%s > "$state_dir/.last-run"
if bash "$SCRIPT_DIR/memory-review-due.sh" >"$test_out"; then
  cat "$test_out"
  echo "Expected recent run to suppress review" >&2
  exit 1
fi
printf '{"session_id":"recent-session"}' | bash "$SCRIPT_DIR/memory-review-hook.sh" >"$hook_out"
if [[ -s "$hook_out" ]]; then
  cat "$hook_out"
  echo "Expected hook to stay quiet when review is not due" >&2
  exit 1
fi
if [[ -f "$state_dir/pending.json" ]]; then
  echo "Expected no pending marker when review is not due" >&2
  exit 1
fi

echo "Checking absent config no-op"
missing_home="$TMP_ROOT/missing/.claude"
CLAUDE_CONFIG_DIR="$missing_home" bash "$SCRIPT_DIR/memory-review-hook.sh" >"$hook_out" </dev/null
if [[ -s "$hook_out" ]]; then
  cat "$hook_out"
  echo "Expected hook to stay quiet when config is absent" >&2
  exit 1
fi
if [[ -d "$missing_home/memory" ]]; then
  echo "Expected hook not to create missing memory directory" >&2
  exit 1
fi

echo "Checking future timestamp recovery"
echo "$(( $(date +%s) + 90000 ))" > "$state_dir/.last-run"
if ! bash "$SCRIPT_DIR/memory-review-due.sh" >"$test_out"; then
  cat "$test_out"
  echo "Expected future timestamp to be treated as due" >&2
  exit 1
fi

echo "Checking hook pending marker"
old_timestamp=$(( $(date +%s) - 90000 ))
echo "$old_timestamp" > "$state_dir/.last-run"
printf '{"session_id":"test-session","cwd":"/tmp/project","transcript_path":"/tmp/transcript.jsonl"}' \
  | bash "$SCRIPT_DIR/memory-review-hook.sh" >"$hook_out"

python3 - "$hook_out" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as f:
    data = json.load(f)

assert data["continue"] is True
assert "systemMessage" in data
PY

pending="$state_dir/pending.json"
if [[ ! -f "$pending" ]]; then
  echo "Expected pending marker at $pending" >&2
  exit 1
fi

python3 - "$pending" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as f:
    data = json.load(f)

assert data["skill"] == "lucid-dreaming"
assert data["session_id"] == "test-session"
assert data["cwd"] == "/tmp/project"
assert data["transcript_path"] == "/tmp/transcript.jsonl"
PY

echo "Checking completion marker"
bash "$SCRIPT_DIR/mark-memory-review-complete.sh" >/dev/null
if [[ -f "$pending" ]]; then
  echo "Expected pending marker to be cleared" >&2
  exit 1
fi
if [[ ! -f "$state_dir/.last-run" ]]; then
  echo "Expected .last-run marker" >&2
  exit 1
fi

echo "Checking installer hook lifecycle"
install_root="$TMP_ROOT/install"
install_home="$install_root/.claude"
install_skills="$install_root/skills"
mkdir -p "$install_home"
python3 - "$install_home/settings.json" "$install_skills/lucid-dreaming/scripts/dream-hook.sh" <<'PY'
import json
import shlex
import sys

settings_path, legacy_hook_script = sys.argv[1:3]
data = {
    "hooks": {
        "Stop": [
            {
                "hooks": [
                    {
                        "type": "command",
                        "command": f"bash {shlex.quote(legacy_hook_script)}",
                        "lucidDreamingHook": f"lucid-dreaming:{legacy_hook_script}",
                        "timeout": 30,
                    }
                ]
            }
        ]
    }
}
with open(settings_path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
PY
CLAUDE_CONFIG_DIR="$install_home" CLAUDE_SKILLS_DIR="$install_skills" bash "$SCRIPT_DIR/install.sh" --hook >/dev/null
CLAUDE_CONFIG_DIR="$install_home" CLAUDE_SKILLS_DIR="$install_skills" bash "$SCRIPT_DIR/install.sh" --hook >/dev/null

python3 - "$install_home/settings.json" "$install_skills/lucid-dreaming/scripts/memory-review-hook.sh" <<'PY'
import json
import sys

settings_path, hook_script = sys.argv[1:3]
with open(settings_path, encoding="utf-8") as f:
    data = json.load(f)

handlers = [
    hook
    for group in data["hooks"]["Stop"]
    for hook in group.get("hooks", [])
    if hook.get("lucidDreamingHook") == f"lucid-dreaming:{hook_script}"
]
assert len(handlers) == 1
assert handlers[0]["type"] == "command"
assert handlers[0]["timeout"] == 30
legacy = [
    hook
    for group in data["hooks"]["Stop"]
    for hook in group.get("hooks", [])
    if hook.get("lucidDreamingHook", "").endswith("/scripts/dream-hook.sh")
]
assert not legacy
PY

CLAUDE_CONFIG_DIR="$install_home" CLAUDE_SKILLS_DIR="$install_skills" bash "$SCRIPT_DIR/install.sh" --uninstall >/dev/null
if [[ -d "$install_skills/lucid-dreaming" ]]; then
  echo "Expected uninstall to remove skill directory" >&2
  exit 1
fi
python3 - "$install_home/settings.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as f:
    data = json.load(f)

for group in data.get("hooks", {}).get("Stop", []):
    for hook in group.get("hooks", []):
        marker = hook.get("lucidDreamingHook")
        assert not (isinstance(marker, str) and marker.startswith("lucid-dreaming:"))
PY

echo "All lucid-dreaming smoke tests passed"
