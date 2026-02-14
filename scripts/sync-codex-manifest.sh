#!/usr/bin/env bash
set -euo pipefail

# Build/refresh ~/.codex/changes/latest.json from current git changes.
# This is a Codex-compatible fallback when native PostToolUse-style hooks are unavailable.

repo_root="${1:-}"
if [ -z "$repo_root" ]; then
  if git rev-parse --show-toplevel >/dev/null 2>&1; then
    repo_root="$(git rev-parse --show-toplevel)"
  else
    echo "Not in a git repo and no repo path provided."
    exit 0
  fi
fi

if ! git -C "$repo_root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Path is not a git repository: $repo_root"
  exit 0
fi

changes_dir="$HOME/.codex/changes"
mkdir -p "$changes_dir"

# Try to keep session id stable per active Codex session.
session_id=""
if [ -f "$HOME/.codex/history.jsonl" ] && command -v jq >/dev/null 2>&1; then
  session_id="$(tail -n 200 "$HOME/.codex/history.jsonl" | jq -r '.session_id // empty' 2>/dev/null | tail -n 1)"
fi
if [ -z "$session_id" ]; then
  session_id="codex-$(date +%Y%m%d)"
fi

manifest="$changes_dir/$session_id.json"
latest="$changes_dir/latest.json"
now="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
project="$(basename "$repo_root")"

# Gather changed files from unstaged + staged + untracked.
changed="$({
  git -C "$repo_root" diff --name-only
  git -C "$repo_root" diff --cached --name-only
  git -C "$repo_root" ls-files --others --exclude-standard
} | awk 'NF' | sort -u)"

if [ ! -f "$manifest" ]; then
  jq -n \
    --arg sid "$session_id" \
    --arg ts "$now" \
    --arg proj "$project" \
    '{session_id:$sid, started:$ts, project:$proj, label:"", changes:[]}' > "$manifest"
fi

if [ -z "$changed" ]; then
  ln -sf "$manifest" "$latest"
  echo "No git changes found; manifest preserved: $manifest"
  exit 0
fi

# Build current change entries from git state.
entries_tmp="$(mktemp)"
{
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    abs="$repo_root/$rel"

    # Prefer first added hunk line from diff; fall back to 1.
    line="$(git -C "$repo_root" diff -U0 -- "$rel" | awk '/^@@/ {gsub("+", "", $3); split($3,a,","); print a[1]; exit}')"
    if [ -z "$line" ]; then
      line="$(git -C "$repo_root" diff --cached -U0 -- "$rel" | awk '/^@@/ {gsub("+", "", $3); split($3,a,","); print a[1]; exit}')"
    fi
    [ -n "$line" ] || line=1

    jq -n \
      --arg file "$abs" \
      --argjson line "$line" \
      --arg tool "codex-sync" \
      --arg ts "$now" \
      '{file:$file, line:$line, tool:$tool, timestamp:$ts}'
  done <<< "$changed"
} | jq -s 'unique_by(.file + ":" + (.line|tostring))' > "$entries_tmp"

# Replace manifest change set with current git-derived view.
out_tmp="$(mktemp)"
jq \
  --arg ts "$now" \
  --slurpfile entries "$entries_tmp" \
  '.updated = $ts | .changes = $entries[0]' \
  "$manifest" > "$out_tmp"
mv "$out_tmp" "$manifest"
rm -f "$entries_tmp"

ln -sf "$manifest" "$latest"

echo "Synced Codex manifest: $manifest"
