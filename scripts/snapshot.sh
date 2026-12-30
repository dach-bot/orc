#!/usr/bin/env bash
# Prints a git tree id for the whole working tree (tracked and untracked files, .gitignore honoured)
# without touching the real index, HEAD, or any file. Use two snapshots to diff one loop round.
set -euo pipefail

idx="$(mktemp -t orc-index.XXXXXX)"
trap 'rm -f "$idx"' EXIT

real_index="$(git rev-parse --git-path index)"
if [[ -f "$real_index" ]]; then
  # git re-reads files that are not older than the index, so the copy must keep the index's mtime.
  cp -p "$real_index" "$idx"
else
  rm -f "$idx"
fi

GIT_INDEX_FILE="$idx" git add -A
GIT_INDEX_FILE="$idx" git write-tree
