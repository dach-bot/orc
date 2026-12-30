#!/usr/bin/env bash
# Summarises what a change adds: production, test and comment lines, plus the longest added comment
# blocks. Defaults to merge-base(base, HEAD) .. current working tree (untracked files included).
#
#   diff-stats.sh                       # branch so far, including uncommitted work
#   diff-stats.sh --from <tree> --to <tree>   # one loop round, from two snapshot.sh ids
#   diff-stats.sh --base main
#   diff-stats.sh --estimate 120        # also prints production plus test lines against the estimate
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
base="" from="" to="" estimate=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --base) base="$2"; shift 2 ;;
    --from) from="$2"; shift 2 ;;
    --to) to="$2"; shift 2 ;;
    --estimate) estimate="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

[[ -z "$estimate" || "$estimate" =~ ^[0-9]+$ ]] || { echo "--estimate takes a number of lines, not: $estimate" >&2; exit 2; }

if [[ -z "$from" ]]; then
  if [[ -z "$base" ]]; then
    base="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
    if [[ -z "$base" ]]; then
      for candidate in master main; do
        if git rev-parse --verify --quiet "$candidate" >/dev/null; then base="$candidate"; break; fi
      done
    fi
  fi
  from="$(git merge-base "$base" HEAD 2>/dev/null)" || {
    echo "diff-stats: no commit to compare with (base: ${base:-none found}); pass --base <ref> or --from <tree-ish>" >&2
    exit 2
  }
fi
[[ -n "$to" ]] || to="$("$here/snapshot.sh")"
for ref in "$from" "$to"; do
  git rev-parse --verify --quiet "$ref^{tree}" >/dev/null || {
    echo "diff-stats: no commit or tree named $ref" >&2
    exit 2
  }
done

git -C "$(git rev-parse --show-toplevel)" -c core.quotePath=off diff -U0 --inter-hunk-context=0 \
  --no-color --no-ext-diff --src-prefix=a/ --dst-prefix=b/ "$from" "$to" -- |
awk -v scope="${from:0:10}..${to:0:10}" -v estimate="$estimate" '
function kind(path) {
  if (path ~ /(^|\/)(plans|\.agent|node_modules|vendor)\// || path ~ /\/generated\// ||
      path ~ /\.(lock|md|json|svg|snap|sql)$/ || path ~ /schema\.gql$/) return "other"
  if (path ~ /(^|\/)(spec|test|tests|__tests__)\// || path ~ /[._](test|spec)\.[a-z]+$/ ||
      path ~ /_test\.go$/) return "test"
  return "prod"
}
function style(path) {
  if (path ~ /\.(rb|rake|py|sh|bash|yml|yaml|toml)$/ || path ~ /(Gemfile|Rakefile)$/) return "hash"
  if (path ~ /\.(ts|tsx|js|jsx|mjs|cjs|go|java|kt|swift|c|h|cpp|rs|css|scss)$/) return "slash"
  return "none"
}
function is_comment(line, st) {
  if (st == "hash") {
    if (line !~ /^#/) return 0
    if (line ~ /^#!/ || line ~ /^# *(frozen_string_literal|encoding|typed|rubocop:|shareable_constant_value)/) return 0
    return 1
  }
  if (st == "slash") {
    if (line ~ /^\/\/ *(eslint-|@ts-|prettier-ignore|go:)/) return 0
    return (line ~ /^(\/\/|\/\*|\*([ \t\/]|$))/)
  }
  return 0
}
function path_in(header) { sub(/\t$/, "", header); return substr(header, 7) }
function hunk_lines(range,  parts) { return split(range, parts, ",") == 2 ? parts[2] + 0 : 1 }
function count(k) { return added[k] && !measured[k] ? "not measured" : comments[k] + 0 }
function close_block() {
  if (block_len >= 3) blocks[++nblocks] = sprintf("%4d lines  %s:%d", block_len, file, block_start)
  block_len = 0
}
!old_left && !new_left && /^--- / { old = path_in($0); next }
!old_left && !new_left && /^\+\+\+ / {
  close_block()
  file = ($0 == "+++ /dev/null") ? old : path_in($0); k = kind(file); st = style(file)
  if (k != "other") files[file] = 1
  next
}
/^@@ / {
  close_block()
  split($3, a, ","); lineno = substr(a[1], 2) + 0
  old_left = hunk_lines($2); new_left = hunk_lines($3)
  next
}
/^\+/ {
  new_left--
  text = substr($0, 2); sub(/^[ \t]+/, "", text); sub(/\r$/, "", text)
  if (text == "") { lineno++; next }
  added[k]++
  if (st != "none") measured[k]++
  else if (k != "other") unmeasured[file] = 1
  if (k != "other" && is_comment(text, st)) {
    comments[k]++
    if (block_len == 0) block_start = lineno
    block_len++
  } else {
    close_block()
  }
  lineno++
  next
}
/^-/ { old_left--; removed[k]++; next }
END {
  close_block()
  n = 0; for (f in files) n++
  nu = 0; for (f in unmeasured) nu++
  pm = measured["prod"]
  printf "scope %s, %d code files\n", scope, n
  printf "prod  +%d -%d  comments %s%s\n", added["prod"], removed["prod"], count("prod"),
    pm ? sprintf(" (%.1f%%)", 100 * comments["prod"] / pm) : ""
  printf "test  +%d -%d  comments %s\n", added["test"], removed["test"], count("test")
  printf "other +%d (plans, docs, generated, lockfiles)\n", added["other"] + 0
  if (estimate != "") {
    size = added["prod"] + added["test"]
    printf "size  %d lines, estimate %d%s\n", size, estimate, (estimate > 0 ? sprintf(" (%.1f times)", size / estimate) : "")
  }
  if (nu) printf "comments not measured in %d files (comment syntax not known)\n", nu
  if (nblocks) {
    for (i = 2; i <= nblocks; i++) {
      v = blocks[i]; j = i - 1
      while (j > 0 && blocks[j] < v) { blocks[j + 1] = blocks[j]; j-- }
      blocks[j + 1] = v
    }
    printf "added comment blocks of 3+ lines: %d (longest %d shown)\n", nblocks, (nblocks < 15 ? nblocks : 15)
    for (i = 1; i <= nblocks && i <= 15; i++) print "  " blocks[i]
  }
}'
