#!/usr/bin/env bash
# Asks Codex or agy for a read-only opinion on a diff, a document or a question, and checks that the
# answer is about that material. Prints a status line, then "answer:", "scope:" and "model:" lines.
#
#   ext-review.sh codex|agy --brief <file> [--from <tree-ish> [--to <tree-ish>] | --doc <file>]
#                 [--model <name>] [--timeout <seconds>]
#
# --to defaults to a fresh snapshot of the working tree. Files of each run stay in <repo>/.orc/.
# Exit codes: 0 OK, 2 usage, 3 UNAVAILABLE, 4 QUOTA, 5 OFF_TARGET.
set -euo pipefail

usage() { sed -n '/^#   /s/^# *//p' "${BASH_SOURCE[0]}" >&2; exit 2; }

tool="${1:-}"
case "$tool" in
  codex) model="" ;;
  agy) model="${ORC_AGY_MODEL:-gemini-4-neon-xhigh}" ;;
  *) usage ;;
esac
shift

brief="" from="" to="" doc="" seconds=1200 answer="" scope=""
while [[ $# -gt 1 && -n "$2" ]]; do
  case "$1" in
    --brief) brief="$2" ;;
    --from) from="$2" ;;
    --to) to="$2" ;;
    --doc) doc="$2" ;;
    --model) model="$2" ;;
    --timeout) seconds="$2" ;;
    *) usage ;;
  esac
  shift 2
done
[[ $# -eq 0 && -n "$brief" ]] || usage
[[ -z "$doc" || -z "$from" ]] || usage
[[ -z "$to" || -n "$from" ]] || usage
[[ -s "$brief" ]] || { echo "ext-review: the brief is missing or empty: $brief" >&2; exit 2; }

finish() {
  echo "$2"
  echo "answer: ${answer:-none}"
  echo "scope: ${scope:-none}"
  echo "model: ${model:-unknown}"
  exit "$1"
}

command -v "$tool" >/dev/null || finish 3 "UNAVAILABLE: $tool is not on PATH"
[[ "$tool" == codex ]] || command -v jq >/dev/null || finish 3 "UNAVAILABLE: agy needs jq, which is not on PATH"

top="$(git rev-parse --show-toplevel)"
if [[ -n "$from" ]]; then
  [[ -n "$to" ]] || to="$("$(dirname "${BASH_SOURCE[0]}")/snapshot.sh")"
  files="$(git -C "$top" diff --name-only "$from" "$to" -- | wc -l | tr -d ' ')"
  if [[ $files -eq 0 ]]; then
    echo "ext-review: no changes between $from and $to in $top" >&2
    exit 2
  fi
  scope="$top $(git rev-parse --short "$from^{tree}")..$(git rev-parse --short "$to^{tree}"), $files files"
else
  scope="$top ${doc:-question only}"
fi

mkdir -p "$top/.orc"
[[ -f "$top/.orc/.gitignore" ]] || echo '*' > "$top/.orc/.gitignore"
run="$(mktemp -d "$top/.orc/$tool.XXXXXX")"
reply="$run/answer.md"
id="$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
{
  cat "$brief"
  if [[ -n "$from" ]]; then
    printf '\n## The change to review\n\n'
    git -C "$top" diff --no-color --no-ext-diff --src-prefix=a/ --dst-prefix=b/ "$from" "$to" --
  elif [[ -n "$doc" ]]; then
    printf '\n## The document: %s\n\n' "$doc"
    cat "$doc"
  fi
  printf '\nEnd of packet %s\n' "$id"
} > "$run/packet.md"

lines="$(wc -l < "$run/packet.md" | tr -d ' ')"
prompt="The file .orc/${run##*/}/packet.md has $lines lines. It holds a brief and the material it is about.
Tool output may be cut, so read the file in ranges until you have seen every line. Then answer the brief.
Change no files. Give the whole answer in your reply, not in a plan file.
End your reply with the line 'Packet: <id>', copying the id from the packet's last line."

cmd=()
limiter="$(command -v timeout || command -v gtimeout || true)"
if [[ -n "$limiter" ]]; then
  cmd=("$limiter" -k 10 "$seconds")
else
  echo "ext-review: no timeout or gtimeout on PATH, running without a time limit" >&2
fi

if [[ "$tool" == codex ]]; then
  cmd+=(codex exec -s read-only --color never --disable memories -C "$top" -o "$reply")
  [[ -z "$model" ]] || cmd+=(-m "$model")
  cmd+=("$prompt You may run read-only commands.")
else
  cmd+=(agy --model "$model" --mode plan --output-format json
    --settings '{"permissions":{"deny":["write_file(*)","command(*)"]}}'
    -p "$prompt Do not run shell commands or tests; use only your file-viewing and search tools.")
fi

rc=0
(cd "$top" && "${cmd[@]}") < /dev/null > "$run/stdout" 2> "$run/stderr" || rc=$?

if [[ "$tool" == codex ]]; then
  [[ -n "$model" ]] || model="$(sed -n '/^model: /{s///p;q;}' "$run/stderr")"
  # stderr also holds the transcript, which can quote any text, so only an error line at the very end
  # of a failed run counts as Codex's own.
  error=""
  if [[ $rc -ne 0 && $rc -ne 124 && $rc -ne 137 ]]; then
    error="$(tail -n 5 "$run/stderr" | grep -iE '^error:' | tail -n 1 || true)"
  fi
else
  jq -r 'select(.status == "SUCCESS") | .response // empty' "$run/stdout" > "$reply" 2>/dev/null || true
  error="$(jq -r '.error // empty' "$run/stdout" 2>/dev/null || true; cat "$run/stderr")"
fi

if [[ $rc -eq 0 ]] && grep -q '[[:alnum:]]' <<< "$(sed "s/Packet://; s/$id//" "$reply" 2>/dev/null)"; then
  answer="$reply"
  grep -qF "$id" "$answer" || finish 5 "OFF_TARGET: the answer does not carry the packet's id"
  finish 0 OK
fi

quota_errors='(code|status|http|error)[^0-9]{0,3}429([^0-9]|$)|RESOURCE_EXHAUSTED|usage limit'
quota_errors="$quota_errors|quota (reached|exceeded|exhausted)|exhausted your (quota|capacity)"
if quota="$(grep -m 1 -iE "$quota_errors" <<< "$error")"; then
  finish 4 "QUOTA: $quota"
fi
if [[ $rc -eq 124 || $rc -eq 137 ]]; then
  finish 3 "UNAVAILABLE: timed out after ${seconds}s"
fi
reason="$(sed -n '/./{p;q;}' <<< "$error")"
reason="${reason:-see $run/stderr}"
if [[ $rc -ne 0 ]]; then
  finish 3 "UNAVAILABLE: $tool exited with $rc: $reason"
fi
finish 3 "UNAVAILABLE: empty answer: $reason"
