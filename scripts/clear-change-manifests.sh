#!/usr/bin/env bash
set -euo pipefail

mode="${1:-all}"

declare -a dirs=()
case "$mode" in
  claude)
    dirs=("$HOME/.claude/changes")
    ;;
  codex)
    dirs=("$HOME/.codex/changes")
    ;;
  agent)
    dirs=("$HOME/.agent/changes" "$HOME/.agents/changes")
    ;;
  all)
    dirs=("$HOME/.claude/changes" "$HOME/.codex/changes" "$HOME/.agent/changes" "$HOME/.agents/changes")
    ;;
  *)
    echo "Usage: $0 [claude|codex|agent|all]" >&2
    exit 2
    ;;
esac

removed=0
for d in "${dirs[@]}"; do
  [ -d "$d" ] || continue

  latest="$d/latest.json"
  if [ -L "$latest" ]; then
    target="$(readlink "$latest" || true)"
    [ -n "$target" ] && [ -f "$target" ] && rm -f "$target" && removed=$((removed+1))
  fi
  [ -e "$latest" ] && rm -f "$latest" && removed=$((removed+1))

  shopt -s nullglob
  files=("$d"/*.json)
  shopt -u nullglob
  if [ ${#files[@]} -gt 0 ]; then
    rm -f "${files[@]}"
    removed=$((removed + ${#files[@]}))
  fi
done

if [ "$removed" -eq 0 ]; then
  echo "No manifests found for mode: $mode"
else
  echo "Cleared $removed manifest file(s) for mode: $mode"
fi
