#!/usr/bin/env bash
# Synchronisiert alle Git-Repos und Worktrees direkt unterhalb eines Ordners.
# Zieht nur per Fast-Forward nach, wenn das Repo sauber ist; alles andere wird gemeldet.
set -u
root="${1:-$(cd "$(dirname "$0")/../.." && pwd)}"

for dir in "$root"/*/; do
  dir="${dir%/}"; name="$(basename "$dir")"
  [ -e "$dir/.git" ] || continue
  cd "$dir" || continue

  git fetch --all --prune -q 2>/dev/null || { echo "!! $name: fetch fehlgeschlagen"; continue; }
  branch="$(git branch --show-current)"
  if [ -z "$branch" ]; then echo "!! $name: detached HEAD"; continue; fi

  if ! upstream="$(git rev-parse --abbrev-ref '@{u}' 2>/dev/null)"; then
    echo "!! $name: $branch hat keinen Upstream (Remote-Branch gelöscht oder umbenannt?)"; continue
  fi

  read -r ahead behind < <(git rev-list --left-right --count "HEAD...@{u}")
  changes="$(git status --porcelain | wc -l | tr -d ' ')"

  if [ "$changes" -gt 0 ]; then
    echo "?? $name: $changes lokale Änderung(en), ahead $ahead, behind $behind – nicht angefasst"
  elif [ "$ahead" -gt 0 ]; then
    echo "?? $name: $ahead eigene Commits, behind $behind – bitte selbst pushen/mergen"
  elif [ "$behind" -gt 0 ]; then
    if git pull --ff-only -q; then echo "ok $name: $behind Commit(s) nachgezogen ($branch)"
    else echo "!! $name: Fast-Forward fehlgeschlagen"; fi
  else
    echo "ok $name: synchron ($branch)"
  fi
done
