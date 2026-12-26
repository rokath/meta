#!/usr/bin/env bash
# SessionStart hook for Claude Code, shared by all repositories.
# Register it in a repository's .claude/settings.json (see ../templates/).
# Runs the read-only session start checks of ../AGENTS.md section 1 before the
# user types anything, shows the result to the user (systemMessage) and hands
# it plus docs/Handoff.md to the agent (additionalContext).
# Never changes anything: no pull, no copy, no commit.
# Runs on Linux, macOS and Windows (Git Bash).

to_unix() {
  # Git Bash on Windows may get C:\... paths; convert them if cygpath exists.
  if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s' "$1"; fi
}

script_dir=$(cd "$(dirname "$(to_unix "$0")")" && pwd) || exit 0
meta_dir=$(cd "$script_dir/../.." && pwd) || exit 0
project_dir=$(to_unix "${CLAUDE_PROJECT_DIR:-$PWD}")
cd "$project_dir" || exit 0
name=$(basename "$project_dir")

json_escape() {
  # Escape a string for use inside a JSON string literal.
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\t/\\t/g' -e 's/\r//g' | awk 'BEGIN{ORS=""} NR>1{print "\\n"} {print}'
}

git_state() {
  # Prints: fetch_state behind ahead (for the repository in the current directory).
  if git fetch --quiet 2>/dev/null; then
    printf 'ok %s %s' "$(git rev-list --count HEAD..@{u} 2>/dev/null || echo '?')" "$(git rev-list --count @{u}..HEAD 2>/dev/null || echo '?')"
  else
    printf 'FAILED ? ?'
  fi
}

msg="━━━━━ $name session start (meta/ai/AGENTS.md) ━━━━━"

# Keybindings: does Enter submit or insert a newline?
kb="$HOME/.claude/keybindings.json"
tpl="$meta_dir/ai/claude/keybindings.json"
if [ ! -f "$kb" ]; then
  kb_state="MISSING"
  msg="$msg
  ⚠️ KEYBINDINGS: ~/.claude/keybindings.json missing -> Enter SUBMITS immediately."
elif cmp -s "$kb" "$tpl"; then
  kb_state="INSTALLED (identical to template)"
  msg="$msg
  ✅ KEYBINDINGS: Enter = newline, Ctrl+X then S = submit (Ctrl+Enter only in some terminals)."
else
  kb_state="PRESENT BUT DIFFERENT from template"
  msg="$msg
  ⚠️ KEYBINDINGS: ~/.claude/keybindings.json differs from the template -> check what Enter does."
fi

# Git of this repository: fetch, behind/ahead, local changes.
read -r fetch_state behind ahead <<EOF
$(git_state)
EOF
branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
changes=$(git status --porcelain 2>/dev/null)
nchanges=$(printf '%s' "$changes" | grep -c . || true)

git_icon="✅"
{ [ "$behind" != "0" ] || [ "$nchanges" != "0" ]; } && git_icon="⚠️"
msg="$msg
  $git_icon GIT: branch $branch, fetch $fetch_state, behind $behind, ahead $ahead, local changes $nchanges."
[ "$behind" != "0" ] && [ "$behind" != "?" ] && msg="$msg
  ⚠️ Local branch is behind origin -> agent will ask about git pull --ff-only."

# The shared rules themselves: is meta up to date?
read -r meta_fetch meta_behind meta_ahead <<EOF
$(cd "$meta_dir" && git_state)
EOF
meta_icon="✅"
[ "$meta_behind" != "0" ] && meta_icon="⚠️"
msg="$msg
  $meta_icon META: fetch $meta_fetch, behind $meta_behind, ahead $meta_ahead."

# Optional private checks of the maintainer (sibling repository pri, not public).
private_checks=""
private_script="$meta_dir/../pri/setup/session-start-check.sh"
if [ -f "$private_script" ]; then
  private_checks=$(bash "$private_script" 2>/dev/null)
  [ -n "$private_checks" ] && msg="$msg
$(printf '%s\n' "$private_checks" | sed 's/^/  /')"
fi
msg="$msg
  ➜ Agent reads AGENTS.md (meta + repository) and docs/Handoff.md and confirms with your first message."

handoff="(no docs/Handoff.md in this repository)"
[ -f docs/Handoff.md ] && handoff=$(cat docs/Handoff.md)

ctx="SessionStart hook results (meta/ai/AGENTS.md section 1, already run by the hook):
- keybindings: $kb_state
- git: branch $branch, fetch $fetch_state, behind origin by $behind, ahead by $ahead
- meta (universal rules): fetch $meta_fetch, behind origin by $meta_behind, ahead by $meta_ahead
- private setup checks (tell the user about each line, suggest the command shown):
${private_checks:-  (none)}
- local changes (git status --porcelain):
${changes:-  (none)}

Mandatory: with your FIRST reply in this session, whatever the user's message says, do the session start report of meta/ai/AGENTS.md section 1 (confirm both AGENTS.md files were read, state how Enter works, summarize the hand-off, ask the open questions such as pull or keybindings copy).

Contents of docs/Handoff.md:
$handoff"

printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' \
  "$(json_escape "$msg")" "$(json_escape "$ctx")"
