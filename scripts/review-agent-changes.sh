#!/usr/bin/env bash
set -euo pipefail

# Keep Codex manifest fresh before review (best-effort).
if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  ~/.codex/skills/zed-workflow/scripts/sync-codex-manifest.sh "$(git rev-parse --show-toplevel)" >/dev/null 2>&1 || true
fi

if ! command -v zed >/dev/null 2>&1; then
  echo "zed CLI not found. Install it from Zed: 'Install CLI'." >&2
  exit 1
fi

manifest="$HOME/.claude/changes/latest.json"
files=""

# 1) Manifest-first (Claude-compatible)
if [ -e "$manifest" ]; then
  real_manifest="$manifest"
  if [ -L "$manifest" ]; then
    real_manifest="$(readlink "$manifest")"
  fi

  if [ -f "$real_manifest" ] && [ -s "$real_manifest" ] && command -v jq >/dev/null 2>&1; then
    files="$(jq -r '[.changes[]? | .file + ":" + ((.line // 1) | tostring)] | unique | .[]' "$real_manifest" 2>/dev/null || true)"
  fi
fi

# 2) Git fallback (Codex-compatible)
if [ -z "$files" ] && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  changed="$({
    git diff --name-only
    git diff --cached --name-only
    git ls-files --others --exclude-standard
  } | awk 'NF' | sort -u)"

  if [ -n "$changed" ]; then
    files="$(
      while IFS= read -r f; do
        [ -n "$f" ] || continue
        line="$(git diff -U0 -- "$f" | awk '/^@@/ {gsub("+", "", $3); split($3,a,","); print a[1]; exit}')"
        [ -n "$line" ] || line=1
        printf '%s:%s\n' "$f" "$line"
      done <<< "$changed"
    )"
  fi
fi

if [ -n "$files" ]; then
  count="$(printf '%s\n' "$files" | awk 'NF' | wc -l | tr -d ' ')"
  echo "Opening $count files..."
  printf '%s\n' "$files" | xargs zed
  exit 0
fi

echo "No changed files found (manifest or git)."
exit 0
