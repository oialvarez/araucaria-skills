#!/usr/bin/env bash
# Wire this harness into Claude Code and Gemini / Antigravity. Safe to re-run.
#
#   ~/.claude/CLAUDE.md, ~/.gemini/GEMINI.md, ~/.gemini/config/GEMINI.md -> AGENTS.md
#   ~/.gemini/config/hooks.json                                      -> hooks/hooks.json
#   ~/.gemini/config/skills/<name>                                   -> skills/<name>
#   ~/.claude/skills, ~/.gemini/antigravity/skills                   -> ~/.gemini/config/skills
#   ~/.local/bin/{agy-pipe,verify-gate,agy-hook-guard}               -> bin/*.sh
#   ~/.claude/settings.json                                          <- merged permissions & hooks
#
# Existing regular files are moved aside as <file>.bak-<timestamp>; real skill folders
# with the same name as a portable skill are left alone and reported.
set -euo pipefail

REPO="$(cd "$(dirname "$0")" && pwd)"
MERGED="$HOME/.gemini/config/skills"
OVERLAY="$HOME/.gemini/config/company.md"
LOCAL_BIN="$HOME/.local/bin"
STAMP="$(date +%Y%m%d-%H%M%S)"

link() { # link <source> <target>
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [ -L "$dst" ]; then
    [ "$(readlink "$dst")" = "$src" ] && return
    rm "$dst"
  elif [ -e "$dst" ]; then
    if [ -d "$dst" ]; then
      echo "skip  $dst is a real directory, not replacing it" >&2
      return
    fi
    mv "$dst" "$dst.bak-$STAMP"
    echo "saved $dst.bak-$STAMP"
  fi
  ln -s "$src" "$dst"
  echo "link  $dst -> $src"
}

# Global instructions
link "$REPO/AGENTS.md" "$HOME/.claude/CLAUDE.md"
link "$REPO/AGENTS.md" "$HOME/.gemini/GEMINI.md"
link "$REPO/AGENTS.md" "$HOME/.gemini/config/GEMINI.md"

# Antigravity lifecycle hooks
link "$REPO/hooks/hooks.json" "$HOME/.gemini/config/hooks.json"

# This repo commits only as Oscar's personal identity: repo-local config plus the githooks/ checks
git -C "$REPO" config --local user.name "Oscar Alvarez"
git -C "$REPO" config --local user.email "oialvarez@gmail.com"
git -C "$REPO" config --local core.hooksPath githooks
chmod +x "$REPO"/githooks/*

# Gate & pipeline CLI binaries
chmod +x "$REPO"/bin/*.sh
mkdir -p "$LOCAL_BIN"
link "$REPO/bin/pipeline.sh" "$LOCAL_BIN/agy-pipe"
link "$REPO/bin/verify-gate.sh" "$LOCAL_BIN/verify-gate"
link "$REPO/bin/hook-guard.sh" "$LOCAL_BIN/agy-hook-guard"

# Portable skills into the merged folder
mkdir -p "$MERGED"
for skill in "$REPO"/skills/*/; do
  skill="${skill%/}"
  link "$skill" "$MERGED/$(basename "$skill")"
done

# Drop links to skills that were renamed or removed from this repo
for entry in "$MERGED"/*; do
  if [ -L "$entry" ] && [ ! -e "$entry" ] && [[ "$(readlink "$entry")" == "$REPO"/* ]]; then
    rm "$entry"
    echo "unlink $entry (gone from repo)"
  fi
done

# Each agent reads the merged folder
link "$MERGED" "$HOME/.claude/skills"
[ -d "$HOME/.gemini/antigravity" ] && link "$MERGED" "$HOME/.gemini/antigravity/skills"

# The overlay AGENTS.md imports must exist, even if empty
if [ ! -e "$OVERLAY" ]; then
  printf '# Company overlay\n\nNothing company-specific yet. See the araucaria-skills README.\n' > "$OVERLAY"
  echo "made  $OVERLAY"
fi

# Merge Claude settings (permissions.allow/deny & hooks) idempotently without wiping local prefs
CLAUDE_SETTINGS="$HOME/.claude/settings.json"
if [ ! -e "$CLAUDE_SETTINGS" ]; then
  cp "$REPO/claude/settings.json" "$CLAUDE_SETTINGS"
  echo "copy  ~/.claude/settings.json"
else
  python3 - "$REPO/claude/settings.json" "$CLAUDE_SETTINGS" <<'PY'
import json, sys
src_path, dst_path = sys.argv[1:3]
with open(src_path, encoding="utf-8") as f:
    src = json.load(f)
with open(dst_path, encoding="utf-8") as f:
    dst = json.load(f)

dst_perms = dst.setdefault("permissions", {})
for key in ("allow", "deny"):
    existing = dst_perms.setdefault(key, [])
    for item in src.get("permissions", {}).get(key, []):
        if item not in existing:
            existing.append(item)

dst["hooks"] = src.get("hooks", {})
if "attribution" in src and "attribution" not in dst:
    dst["attribution"] = src["attribution"]

with open(dst_path, "w", encoding="utf-8") as f:
    json.dump(dst, f, indent=2)
    f.write("\n")
PY
  echo "merge ~/.claude/settings.json (permissions & hooks)"
fi

echo "done"
