#!/usr/bin/env bash
# Checks the data of an orc:list page and writes the page next to it: list.json gives list.html.
# Prints the path of the page, or one line per problem on stderr.
#
#   list-page.sh <list.json>
#
# Exit codes: 0 OK, 1 bad data (no page is written), 2 usage or no jq.
set -euo pipefail

[[ $# -eq 1 && -n "$1" ]] || { sed -n '/^#   /s/^# *//p' "${BASH_SOURCE[0]}" >&2; exit 2; }
[[ -f "$1" ]] || { echo "list-page: no such file: $1" >&2; exit 2; }
command -v jq >/dev/null || { echo "list-page: needs jq, which is not on PATH" >&2; exit 2; }

page="$(jq -nj --rawfile list "$1" --rawfile page "$(dirname "${BASH_SOURCE[0]}")/../skills/list/page.html" '
def at($key): if type == "object" then .[$key] else null end;
def text: type == "string" and test("\\S");
def texts: type == "array" and length > 0 and all(.[]; text);
def need($keys): . as $item | $keys[] | select(. as $key | $item | at($key) | text | not) | "\(.) is missing or not text";
def need_list($keys): . as $item | $keys[] | select(. as $key | $item | at($key) | texts | not) | "\(.) is missing or not a list of texts";
def optional($keys): . as $item | $keys[] | select(. as $key | $item | at($key) | type | IN("string", "null") | not) | "\(.) is not text";
def only($known): if type == "object" then (keys - $known)[] | "\(.) is not a known field" else empty end;
def items($key): at($key) | if type == "array" then to_entries[] else empty end;
def filled($key): at($key) | type == "array" and length > 0;

def problems:
  need(["id", "title", "result", "conversation"]),
  (("summary", "steps") as $key | select(filled($key) | not) | "\($key) is missing or empty"),
  (items("summary") | "summary entry \(.key + 1): " + (.value |
    need(["title"]),
    need_list(["short", "long"]),
    only(["title", "flow", "short", "long"]),
    (select(at("flow") != null) | need_list(["flow"])))),
  (items("steps") | (.value | at("id") | if text then "step \(.): " else null end) as $name
    | ($name // "step \(.key + 1): ") + (.value |
      need(["id", "title", "expect"]),
      optional(["do", "run", "where", "careful"]),
      only(["id", "title", "where", "careful", "do", "run", "expect", "fail", "done"]),
      (select(at("done") | . == null or type == "boolean" | not) | "done is not true or false"),
      (select((at("do") | text) or (at("run") | text) | not) | "do and run are both missing"),
      (select(filled("fail") | not) | "fail has no branch"),
      (items("fail") | "fail branch \(.key + 1): " + (.value |
        need(["if", "then"]),
        optional(["run"]),
        only(["if", "then", "run"]))))),
  ([items("steps").value | at("id") | select(text)] | group_by(.)[] | select(length > 1)
    | "step \(.[0]): \(length) steps have this id");

($list | try fromjson catch ("not valid JSON: \(split(" (while parsing")[0])\n" | "list-page: " + . | halt_error(1)))
| [problems] as $problems
| if $problems != [] then $problems | map("list-page: \(.)\n") | add | halt_error(1) else . end
| ($page | split("%TITLE%")) as [$start, $rest]
| ($rest | split("%DATA%")) as [$middle, $end]
| $start + "<title>\(.title | @html)</title>" + $middle + (tojson | split("<") | join("\\u003c")) + $end
')"

out="$(cd "$(dirname "$1")" && pwd)/$(basename "$1" .json).html"
printf '%s\n' "$page" > "$out"
echo "$out"
