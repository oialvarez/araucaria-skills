#!/usr/bin/env bash
# Dual-protocol lifecycle guard for Antigravity (camelCase JSON) and Claude Code (snake_case JSON).
# Enforces branch push bans globally, and strict role file/command fences when .agents/pipeline/ACTIVE exists.
set -euo pipefail

REAL_BIN_DIR="$(python3 -c 'import os,sys; print(os.path.dirname(os.path.realpath(sys.argv[1])))' "$0")"
VERIFY_GATE="$REAL_BIN_DIR/verify-gate.sh"

exec python3 -c '
import fnmatch
import json
import os
import re
import subprocess
import sys

verify_gate = sys.argv[1]
raw = sys.stdin.read().strip()
if not raw:
    print("{}")
    sys.exit(0)

payload = json.loads(raw)
is_agy = "toolCall" in payload or "hookEventName" in payload
event = payload.get("hookEventName") or payload.get("hook_event_name") or "PreToolUse"
cwd = payload.get("cwd") or os.getcwd()

def find_repo_root(start: str) -> str:
    cur = os.path.abspath(start)
    while True:
        if os.path.exists(os.path.join(cur, ".git")):
            return cur
        parent = os.path.dirname(cur)
        if parent == cur:
            return os.path.abspath(start)
        cur = parent

repo = find_repo_root(cwd)
active_file = os.path.join(repo, ".agents", "pipeline", "ACTIVE")

def deny(reason: str) -> None:
    if is_agy:
        print(json.dumps({"decision": "deny", "reason": f"[HARD GATE] {reason}"}))
        sys.exit(0)
    out = {
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": f"[HARD GATE] {reason}",
        }
    }
    print(json.dumps(out))
    sys.stderr.write(f"[HARD GATE] {reason}\n")
    sys.exit(2)

def allow() -> None:
    if is_agy:
        print(json.dumps({"decision": "allow"} if event == "PreToolUse" else {"decision": "stop"}))
    else:
        print("{}")
    sys.exit(0)

if event == "Stop":
    allow()

if is_agy:
    tc = payload.get("toolCall", {}) or {}
    tool = tc.get("name", "")
    args = tc.get("args", {}) or {}
    target_path = args.get("Path") or ""
    cmd = args.get("CommandLine") or ""
else:
    tool = payload.get("tool_name", "")
    args = payload.get("tool_input", {}) or {}
    target_path = args.get("file_path") or args.get("path") or ""
    cmd = args.get("command") or ""

is_write_tool = tool in {"write_file", "edit_file", "Write", "Edit", "MultiEdit"}
is_cmd_tool = tool in {"run_command", "Bash"}

# 1. Global universal guards (always active, even without an active pipeline)
def resolve_git_push_dir(prefix: str, fallback_cwd: str) -> str:
    cur_dir = os.path.realpath(fallback_cwd)
    for m in re.finditer(r"(?:^|[;&|]+)\s*cd\s+([^\s;&|]+)|\bgit\s+-C\s+([^\s;&|]+)", prefix):
        raw_target = (m.group(1) or m.group(2) or "").strip("\"\x27")
        if not raw_target:
            continue
        expanded = os.path.expanduser(os.path.expandvars(raw_target))
        cur_dir = os.path.realpath(expanded if os.path.isabs(expanded) else os.path.join(cur_dir, expanded))
    return cur_dir

if is_cmd_tool and cmd:
    # The session cwd is often another repo, so also honour a command that runs git in the harness
    # repo explicitly: cd <path>/araucaria-skills ... or git -C <path>/araucaria-skills ...
    targets_harness = re.search(r"(\bcd\s+|\bgit\s+-C\s+)[\"]?\S*/araucaria-skills/?[\"]?(\s|&&|;|$)", cmd)
    is_harness_repo = os.path.basename(repo) == "araucaria-skills" or bool(targets_harness)
    alviel_root = os.path.realpath(os.path.expanduser("~/workspace/alviel"))
    protected_ref = re.compile(r"(\bmain\b|\bmaster\b|:main\b|:master\b|refs/heads/(main|master))")
    # araucaria-skills and solo repos under ~/workspace/alviel take direct pushes to main/master
    for seg_match in re.finditer(r"\bgit\b[^;&|]*\bpush\b[^;&|]*", cmd):
        if protected_ref.search(seg_match.group(0)):
            push_dir = resolve_git_push_dir(cmd[:seg_match.end()], cwd)
            is_alviel_push = push_dir == alviel_root or push_dir.startswith(alviel_root + os.sep)
            if not (is_harness_repo or is_alviel_push):
                deny("Direct git push to main/master is forbidden by global policy.")
    bad_stage_pat = r"\bgit\s+add\b.*(\.agents|\.gemini)" if is_harness_repo else r"\bgit\s+add\b.*(\.agents|\.claude|\.gemini|SKILL\.md)"
    if re.search(bad_stage_pat, cmd):
        deny("Staging agent internals (.agents/, .claude/, .gemini/, SKILL.md) is forbidden.")

# If no active pipeline in this repo, global checks passed -> allow
if not os.path.isfile(active_file):
    allow()

feature_id = open(active_file, encoding="utf-8").read().strip()
pipe_dir = os.path.join(repo, ".agents", "pipeline", feature_id)
state_path = os.path.join(pipe_dir, "state.json")
if not os.path.isfile(state_path):
    deny(f"Active pipeline '\''{feature_id}'\'' is missing state.json. Run '\''agy-pipe clean {feature_id}'\'' or re-init.")

state = json.load(open(state_path, encoding="utf-8"))
role = state.get("current_role", "")
spec_path = os.path.join(pipe_dir, "01-spec.json")
spec = json.load(open(spec_path, encoding="utf-8")) if os.path.isfile(spec_path) else {}

def rel_to_repo(p: str) -> str:
    ap = p if os.path.isabs(p) else os.path.abspath(os.path.join(cwd, p))
    return os.path.relpath(ap, repo).replace("\\", "/")

def matches_any(rel_path: str, patterns: list[str]) -> bool:
    return any(fnmatch.fnmatch(rel_path, pat) or rel_path == pat for pat in patterns)

# 2. Protect pipeline control plane and enforce strict role write-fences
if is_write_tool and target_path:
    rel = rel_to_repo(target_path)
    if rel in {".agents/pipeline/ACTIVE", f".agents/pipeline/{feature_id}/state.json"}:
        deny("Agents cannot modify pipeline control state (ACTIVE / state.json). Only agy-pipe can advance stages.")
    base = os.path.basename(rel)
    if base in {"hook-guard.sh", "verify-gate.sh", "pipeline.sh", "hooks.json", "agy-hook-guard", "verify-gate", "agy-pipe"}:
        deny("Modifying gate or hook scripts during an active pipeline is forbidden.")

    if role == "planner":
        allowed = {
            f".agents/pipeline/{feature_id}/01-spec.json",
            f".agents/pipeline/{feature_id}/01-spec.md",
        }
        if rel not in allowed:
            deny(f"Planner is READ-ONLY on repository files. Attempted write: {rel}")

    elif role == "implementor":
        allowed_pipe = f".agents/pipeline/{feature_id}/02-"
        prod_pats = spec.get("allowed_prod_paths", [])
        test_pats = spec.get("allowed_test_paths", [])
        if not (rel.startswith(allowed_pipe) or matches_any(rel, prod_pats + test_pats)):
            deny(f"Implementor write outside allowed_prod_paths/allowed_test_paths in 01-spec.json: {rel}")

    elif role == "integrator":
        allowed_pipe = f".agents/pipeline/{feature_id}/03-"
        test_pats = spec.get("allowed_test_paths", [])
        is_it = any(tok in rel for tok in ("IT.", "IntegrationTest", "test/integration", "e2e/"))
        if not (rel.startswith(allowed_pipe) or (matches_any(rel, test_pats) and is_it)):
            deny(f"Integrator is forbidden from modifying production source or non-IT files: {rel}")

    elif role == "securator":
        allowed = {
            f".agents/pipeline/{feature_id}/04-security-audit.json",
            f".agents/pipeline/{feature_id}/04-security-audit.md",
        }
        if rel not in allowed:
            deny(f"Securator is strictly READ-ONLY on the repository. Attempted write: {rel}")

    elif role == "ready_to_commit":
        deny(f"Workspace is frozen at ready_to_commit (locked_tree_hash). Editing '\''{rel}'\'' would invalidate audit.")

# 3. Shell command guards during active pipeline
if is_cmd_tool and cmd:
    stripped_cmd = cmd.strip()
    is_orchestrator_call = bool(
        re.match(r"^(?:[A-Za-z_][A-Za-z0-9_]*=\S+\s+)*(?:\S*/)?(agy-pipe|pipeline\.sh|verify-gate|verify-gate\.sh)\b", stripped_cmd)
        and not re.search(r"[;&|`]|\$\(", stripped_cmd)
    )
    if not is_orchestrator_call:
        if re.search(r"(\.agents/pipeline/ACTIVE|state\.json)", cmd) and re.search(
            r"(>|tee\b|\bmv\b|\brm\b|\bcp\b|\bsed\s+-i|\bperl\s+-pi|\bchmod\b|\btruncate\b)", cmd
        ):
            deny("Shell mutation of pipeline control files (ACTIVE / state.json) is forbidden.")

        if role in {"planner", "securator"}:
            mutating = re.compile(
                r"(\bgit\s+(commit|checkout|switch|reset|clean|stash|merge|rebase|apply|cherry-pick)\b|"
                r"\bsed\s+-i\b|\bperl\s+-pi\b|\bprettier\b.*--write|\brm\s+|\bmv\s+)"
            )
            if mutating.search(cmd):
                deny(f"Role '\''{role}'\'' is read-only; mutating shell command blocked: {cmd}")
            cleaned = re.sub(r"(\d?&?>\s*/dev/null|2>&1)", "", cmd)
            for m in re.finditer(r">{1,2}\s*([^\s;&|]+)", cleaned):
                dest = m.group(1).strip("'\''\"")
                allowed_prefix = f".agents/pipeline/{feature_id}/" + ("01-" if role == "planner" else "04-")
                if not (dest.startswith("/tmp/") or allowed_prefix in dest):
                    deny(f"Role '\''{role}'\'' cannot redirect shell output to '\''{dest}'\''.")

    if re.search(r"\bprettier\b.*--write\s+['\''\"]?(src|\.)\b", cmd):
        deny("Mass Prettier formatting on existing source trees is forbidden by commit hygiene.")

    if re.search(r"\bgit\b.*\bcommit\b", cmd) or re.search(r"\bgh\s+pr\s+create\b", cmd):
        if role != "ready_to_commit":
            deny(f"git commit / gh pr create blocked: pipeline is at stage '\''{role}'\'', not '\''ready_to_commit'\''.")
        res = subprocess.run([verify_gate, "commit", repo], cwd=repo, capture_output=True, text=True)
        if res.returncode != 0:
            deny(f"Release Lock (Gate 5) failed:\n{res.stdout.strip()} {res.stderr.strip()}")

allow()
' "$VERIFY_GATE"
