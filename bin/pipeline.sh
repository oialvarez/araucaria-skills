#!/usr/bin/env bash
# Deterministic Assembly Pipeline Master Runner & State Cleaner
# Commands:
#   agy-pipe init    <FEATURE_ID> "<brief>" [story|bug|refactor]
#   agy-pipe status
#   agy-pipe next                                        # Print prompt for current role (Antigravity UI flow)
#   agy-pipe advance [--retry]                           # Run verify-gate for current role & advance state.json
#   agy-pipe run     <FEATURE_ID> "<brief>" [story|bug|refactor]  # Autonomous headless loop (AGENT_CLI=claude)
#   agy-pipe clean   [FEATURE_ID]                        # Remove feature state & unlock workspace
set -euo pipefail

REAL_BIN_DIR="$(python3 -c 'import os,sys; print(os.path.dirname(os.path.realpath(sys.argv[1])))' "$0")"
VERIFY_GATE="$REAL_BIN_DIR/verify-gate.sh"
REPO_DIR="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
PIPE_ROOT="$REPO_DIR/.agents/pipeline"
ACTIVE_FILE="$PIPE_ROOT/ACTIVE"
AGENT_CLI="${AGENT_CLI:-claude}"
MAX_RETRIES="${MAX_RETRIES:-2}"

cmd="${1:-}"
shift || true

ensure_git_exclude() {
  local exclude="$REPO_DIR/.git/info/exclude"
  if [ -d "$REPO_DIR/.git" ] && ! grep -qxF ".agents/" "$exclude" 2>/dev/null; then
    mkdir -p "$(dirname "$exclude")"
    printf '\n.agents/\n' >> "$exclude"
  fi
}

update_state() { # update_state <state_file> <python_snippet>
  python3 - "$1" "$2" <<'PY'
import datetime, json, sys
path, expr = sys.argv[1], sys.argv[2]
st = json.load(open(path, encoding="utf-8"))
now = datetime.datetime.now(datetime.timezone.utc).isoformat()
exec(expr, {"st": st, "now": now})
st["updated_at"] = now
with open(path, "w", encoding="utf-8") as f:
    json.dump(st, f, indent=2)
    f.write("\n")
PY
}

role_prompt() {
  local role="$1" fid="$2"
  printf "Activate skill 'pipe-%s' for feature '%s'. Read ONLY disk contracts in .agents/pipeline/%s/ and repository files. Write your standardized contract artifacts and stop." "$role" "$fid" "$fid"
}

invoke_isolated_role() { # invoke_isolated_role <role> <feature_id>
  local role="$1" fid="$2"
  local prompt
  prompt="$(role_prompt "$role" "$fid")"
  echo ">>> [PIPELINE] Spawning isolated '${role}' process via ${AGENT_CLI}..."
  if [ "$AGENT_CLI" = "claude" ]; then
    command -v claude >/dev/null 2>&1 || { echo "FAIL: 'claude' CLI not found in PATH." >&2; exit 1; }
    claude -p "$prompt"
  elif [ "$AGENT_CLI" = "agy" ] || [ "$AGENT_CLI" = "antigravity" ]; then
    if command -v "$AGENT_CLI" >/dev/null 2>&1; then
      "$AGENT_CLI" -p "$prompt"
    else
      cat >&2 <<EOF
FAIL: '$AGENT_CLI' CLI binary is not installed in PATH on this machine.
Use one of:
  1. Headless Claude Code: AGENT_CLI=claude agy-pipe run $fid "<brief>"
  2. Antigravity UI interactive loop (zero CLI dependency):
     - Run role prompt:  agy-pipe next
     - Verify & advance: agy-pipe advance
EOF
      exit 1
    fi
  else
    echo "FAIL: Unsupported AGENT_CLI='$AGENT_CLI' (use 'claude', 'agy', or 'antigravity')." >&2
    exit 1
  fi
}

case "$cmd" in
  init)
    fid="${1:?Usage: agy-pipe init <FEATURE_ID> \"<brief>\" [story|bug|refactor]}"
    brief="${2:?Brief is required}"
    wtype="${3:-story}"
    branch="$(git -C "$REPO_DIR" branch --show-current)"
    if [[ "$branch" =~ ^(main|master|dev)$ ]]; then
      echo "FAIL: Refusing to initialize pipeline on protected branch '$branch'." >&2
      exit 1
    fi
    ensure_git_exclude
    mkdir -p "$PIPE_ROOT/$fid"
    baseline_hash="$("$VERIFY_GATE" hash "$REPO_DIR")"
    python3 - "$PIPE_ROOT/$fid/state.json" "$fid" "$wtype" "$brief" "$branch" "$baseline_hash" <<'PY'
import datetime, json, sys
path, fid, wtype, brief, branch, bhash = sys.argv[1:7]
now = datetime.datetime.now(datetime.timezone.utc).isoformat()
state = {
    "feature_id": fid,
    "work_type": wtype,
    "brief": brief,
    "branch": branch,
    "current_role": "planner",
    "retries": 0,
    "baseline_tree_hash": bhash,
    "implementor_prod_hash": "",
    "locked_tree_hash": "",
    "gates": {
        "planner": "PENDING",
        "implementor": "PENDING",
        "integrator": "PENDING",
        "securator": "PENDING"
    },
    "created_at": now,
    "updated_at": now
}
with open(path, "w", encoding="utf-8") as f:
    json.dump(state, f, indent=2)
    f.write("\n")
PY
    printf '%s\n' "$fid" > "$ACTIVE_FILE"
    echo "OK: Initialized '$fid' at stage 'planner' on branch '$branch'."
    echo "NEXT PROMPT: $(role_prompt planner "$fid")"
    ;;

  status)
    if [ ! -f "$ACTIVE_FILE" ]; then
      echo "IDLE: No active pipeline in $REPO_DIR"
      exit 0
    fi
    fid="$(cat "$ACTIVE_FILE")"
    cat "$PIPE_ROOT/$fid/state.json"
    ;;

  next)
    [ -f "$ACTIVE_FILE" ] || { echo "IDLE: No active pipeline in $REPO_DIR" >&2; exit 1; }
    fid="$(cat "$ACTIVE_FILE")"
    sfile="$PIPE_ROOT/$fid/state.json"
    role="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["current_role"])' "$sfile")"
    if [ "$role" = "ready_to_commit" ]; then
      echo "All 4 gates passed. Run commit-message workflow, then: agy-pipe clean $fid"
    else
      role_prompt "$role" "$fid"
      echo ""
    fi
    ;;

  advance)
    [ -f "$ACTIVE_FILE" ] || { echo "FAIL: No active pipeline." >&2; exit 1; }
    retry_flag="${1:-}"
    fid="$(cat "$ACTIVE_FILE")"
    sfile="$PIPE_ROOT/$fid/state.json"
    role="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["current_role"])' "$sfile")"

    if "$VERIFY_GATE" "$role" "$REPO_DIR"; then
      case "$role" in
        planner)
          update_state "$sfile" 'st["gates"]["planner"]="PASS"; st["current_role"]="implementor"'
          ;;
        implementor)
          prod_hash="$(python3 - "$REPO_DIR" "$PIPE_ROOT/$fid/01-spec.json" <<'PY'
import fnmatch, hashlib, json, os, subprocess, sys
repo, sp = sys.argv[1:3]
pats = json.load(open(sp, encoding="utf-8")).get("allowed_prod_paths", [])
h = hashlib.sha256()
head = subprocess.run(["git", "rev-parse", "--verify", "HEAD"], cwd=repo, capture_output=True, text=True)
h.update((f"HEAD:{head.stdout.strip()}\n" if head.returncode == 0 else "HEAD:UNBORN\n").encode())
st = subprocess.run(["git", "status", "--porcelain", "-uall", "--", ".", ":(exclude).agents"], cwd=repo, capture_output=True, text=True)
for line in sorted(l for l in st.stdout.splitlines() if l.strip()):
    rel = line[3:].split(" -> ")[-1].strip().strip('"')
    if any(fnmatch.fnmatch(rel, p) or rel == p for p in pats):
        h.update(line.encode() + b"\n")
        full = os.path.join(repo, rel)
        if os.path.isfile(full):
            h.update(hashlib.sha256(open(full, "rb").read()).hexdigest().encode() + b"\n")
print(h.hexdigest())
PY
)"
          update_state "$sfile" "st['gates']['implementor']='PASS'; st['implementor_prod_hash']='$prod_hash'; st['current_role']='integrator'"
          ;;
        integrator)
          update_state "$sfile" 'st["gates"]["integrator"]="PASS"; st["current_role"]="securator"'
          ;;
        securator)
          t_hash="$("$VERIFY_GATE" hash "$REPO_DIR")"
          update_state "$sfile" "st['gates']['securator']='PASS'; st['locked_tree_hash']='$t_hash'; st['current_role']='ready_to_commit'"
          ;;
        ready_to_commit)
          "$VERIFY_GATE" commit "$REPO_DIR"
          ;;
      esac
      next_role="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["current_role"])' "$sfile")"
      echo "OK: Stage '$role' -> '$next_role'"
      if [ "$next_role" != "ready_to_commit" ]; then
        echo "NEXT PROMPT: $(role_prompt "$next_role" "$fid")"
      else
        echo "READY: All 4 gates passed. Follow commit-message, then run: agy-pipe clean $fid"
      fi
    else
      if [ "$retry_flag" = "--retry" ] && [ "$role" != "planner" ]; then
        retries="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["retries"])' "$sfile")"
        if [ "$retries" -ge "$MAX_RETRIES" ]; then
          echo "HALT: Max retries ($MAX_RETRIES) exhausted at stage '$role'." >&2
          exit 1
        fi
        update_state "$sfile" 'st["retries"] += 1; st["current_role"] = "implementor"; st["gates"]["implementor"] = "PENDING"; st["gates"]["integrator"] = "PENDING"; st["gates"]["securator"] = "PENDING"'
        echo "RETRY $((retries + 1))/$MAX_RETRIES: Returned to 'implementor'. NEXT PROMPT: $(role_prompt implementor "$fid")" >&2
      fi
      exit 1
    fi
    ;;

  run)
    fid="${1:?Usage: agy-pipe run <FEATURE_ID> \"<brief>\" [story|bug|refactor]}"
    brief="${2:?Brief is required}"
    wtype="${3:-story}"
    [ -f "$ACTIVE_FILE" ] || "$0" init "$fid" "$brief" "$wtype"
    sfile="$PIPE_ROOT/$fid/state.json"

    while true; do
      role="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["current_role"])' "$sfile")"
      [ "$role" = "ready_to_commit" ] && break

      invoke_isolated_role "$role" "$fid"
      if "$0" advance; then
        continue
      fi

      if [ "$role" = "planner" ]; then
        echo "HALT: Planner failed Gate 1. Resolve unknowns before proceeding." >&2
        exit 1
      fi

      retries="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["retries"])' "$sfile")"
      if [ "$retries" -ge "$MAX_RETRIES" ]; then
        echo "HALT: Max retries ($MAX_RETRIES) exhausted at stage '$role'." >&2
        exit 1
      fi
      update_state "$sfile" 'st["retries"] += 1; st["current_role"] = "implementor"; st["gates"]["implementor"] = "PENDING"; st["gates"]["integrator"] = "PENDING"; st["gates"]["securator"] = "PENDING"'
      echo ">>> [RETRY $((retries + 1))/$MAX_RETRIES] Returning to 'implementor' with failure artifacts on disk..."
    done

    "$VERIFY_GATE" commit "$REPO_DIR"
    echo "READY: All 4 stages + Release Lock passed for '$fid'. Ready for commit-message."
    ;;

  clean)
    fid="${1:-}"
    if [ -z "$fid" ] && [ -f "$ACTIVE_FILE" ]; then
      fid="$(cat "$ACTIVE_FILE")"
    fi
    [ -n "$fid" ] || { echo "FAIL: Specify <FEATURE_ID> to clean." >&2; exit 1; }
    rm -rf "$PIPE_ROOT/$fid" "$PIPE_ROOT/archive"
    if [ -f "$ACTIVE_FILE" ] && [ "$(cat "$ACTIVE_FILE")" = "$fid" ]; then
      rm -f "$ACTIVE_FILE"
    fi
    rmdir "$PIPE_ROOT" 2>/dev/null || true
    echo "CLEAN: Removed working state for '$fid' and unlocked workspace."
    ;;

  *)
    echo "Usage: agy-pipe {init|status|next|advance|run|clean}" >&2
    exit 1
    ;;
esac
