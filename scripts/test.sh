#!/usr/bin/env bash
# Runs every test_* function below in its own throwaway directory, in parallel, with stub codex and
# agy commands: no model runs, no network. A case passes with exit 0 and is skipped with exit 77.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scripts="$ROOT/scripts"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
unset ORC_AGY_MODEL

skip() { echo "$1"; exit 77; }
is() { [[ "$1" == "$2" ]] || { printf 'expected: %s\ngot:      %s\n' "$2" "$1"; exit 1; }; }
has() { [[ "$1" == *"$2"* ]] || { printf 'expected to find: %s\nin:\n%s\n' "$2" "$1"; exit 1; }; }
lacks() { [[ "$1" != *"$2"* ]] || { printf 'expected not to find: %s\nin:\n%s\n' "$2" "$1"; exit 1; }; }

new_repo() {
  git init -q repo
  cd repo
  printf 'x = 1\n' > calc.py
  git add -A
  git commit -qm init
  top="$(git rev-parse --show-toplevel)"
}

# --- snapshot.sh

test_snapshot_racy_edit() {
  new_repo
  local second=""
  until [[ "$second" == "$(date +%s)" ]]; do
    second="$(date +%s)"
    printf 'old\n' > f
    git add f
    printf 'new\n' > f
  done
  sleep 1.1
  is "$(git show "$("$scripts/snapshot.sh"):f")" new
}

test_snapshot_untracked_and_ignored() {
  new_repo
  printf 'ignored\n' > .gitignore
  printf 'a\n' > untracked
  printf 'b\n' > ignored
  is "$(git ls-tree --name-only "$("$scripts/snapshot.sh")" | tr '\n' ' ')" ".gitignore calc.py untracked "
  is "$(git diff --cached --name-only)" ""
}

test_snapshot_from_subdirectory() {
  new_repo
  mkdir sub
  printf 'a\n' > sub/a
  printf 'x = 2\n' > calc.py
  local tree
  tree="$("$scripts/snapshot.sh")"
  cd sub
  is "$("$scripts/snapshot.sh")" "$tree"
  is "$(git show "$tree:calc.py")" "x = 2"
}

# --- diff-stats.sh

test_stats_unusual_paths() {
  new_repo
  printf '# one\na = 1\n' > 'a b.rb'
  printf '# one\na = 1\n' > 'ünï.rb'
  printf 'text\n' > 'read me.md'
  local out
  out="$("$scripts/diff-stats.sh")"
  has "$out" ", 2 code files"
  has "$out" "prod  +4 -0  comments 2 (50.0%)"
  has "$out" "other +1 "
}

test_stats_lines_that_look_like_headers() {
  new_repo
  printf -- '-- gone\n-- x\nkeep\n' > q.lua
  git add -A
  git commit -qm lua
  printf '++ b/x.py\n++ b/y.py\nkeep\n' > q.lua
  printf '# one\n' >> calc.py
  local out
  out="$("$scripts/diff-stats.sh" --from HEAD)"
  has "$out" ", 2 code files"
  has "$out" "prod  +3 -2  comments 1 "
}

test_stats_star_lines() {
  new_repo
  printf '*p = 3\n*q = 4\n**r = 5\n' > p.go
  printf '/**\n * Text.\n *\n */\nlet a\n' > a.ts
  local out
  out="$("$scripts/diff-stats.sh")"
  has "$out" "prod  +8 -0  comments 4 (50.0%)"
  has "$out" "4 lines  a.ts:1"
  lacks "$out" "p.go:"
}

test_stats_unknown_syntax() {
  new_repo
  local ext out
  for ext in html.erb vue html php; do printf '<!-- note -->\n<p>\n' > "v.$ext"; done
  out="$("$scripts/diff-stats.sh")"
  has "$out" "prod  +8 -0  comments not measured"
  has "$out" "comments not measured in 4 files"
  printf '# one\na = 1\n' > a.rb
  out="$("$scripts/diff-stats.sh")"
  has "$out" "prod  +10 -0  comments 1 (50.0%)"
  has "$out" "comments not measured in 4 files"
}

test_stats_crlf_blank_lines() {
  new_repo
  printf '/*\r\n *\r\n */\r\n\r\nlet a\r\n' > a.ts
  has "$("$scripts/diff-stats.sh")" "prod  +4 -0  comments 3 (75.0%)"
}

test_stats_ignore_diff_config() {
  new_repo
  git config diff.relative true
  git config diff.noprefix true
  mkdir sub
  printf '# one\n' > one.py
  cd sub
  has "$("$scripts/diff-stats.sh")" "prod  +1 -0  comments 1 "
}

test_stats_unknown_ref() {
  new_repo
  local rc=0
  "$scripts/diff-stats.sh" --from no-such-ref > out 2> err || rc=$?
  is "$rc $(cat out) $(cat err)" "2  diff-stats: no commit or tree named no-such-ref"
}

test_stats_estimate() {
  new_repo
  mkdir tests
  printf 'a = 1\nb = 2\n' > a.py
  printf 'a = 1\n' > tests/a.py
  printf 'text\n' > notes.md
  local out
  out="$("$scripts/diff-stats.sh" --estimate 2)"
  has "$out" "prod  +2 "
  has "$out" "test  +1 "
  has "$out" "size  3 lines, estimate 2 (1.5 times)"
  has "$("$scripts/diff-stats.sh" --estimate 0)" "size  3 lines, estimate 0"
  lacks "$("$scripts/diff-stats.sh")" "estimate"
  local rc=0
  "$scripts/diff-stats.sh" --estimate about-50 2> /dev/null || rc=$?
  is "$rc" 2
}

test_stats_no_base() {
  local rc=0
  git init -q empty
  (cd empty && "$scripts/diff-stats.sh") > out 2> err || rc=$?
  is "$rc $(cat out) $(wc -l < err | tr -d ' ')" "2  1"
  new_repo
  git branch -m topic
  rc=0
  "$scripts/diff-stats.sh" > out 2> err || rc=$?
  is "$rc $(cat out) $(wc -l < err | tr -d ' ')" "2  1"
  has "$(cat err)" "--base"
  has "$(cat err)" "--from"
}

# --- ext-review.sh

# One stub plays both CLIs. STUB selects the behaviour, with the error texts the real CLIs print.
# Exit 9 means ext-review.sh passed the wrong flags or stdin, or leaked the packet id into the prompt.
make_stubs() {
  mkdir "$tmp/none" "$tmp/stubs"
  cat > "$tmp/stubs/codex" <<'STUB'
#!/usr/bin/env bash
tool="${0##*/}"
case "$tool $*" in
  "codex exec -s read-only "*) ;;
  "agy "*"--mode plan "*'"deny":["write_file(*)","command(*)"]'*) ;;
  *) exit 9 ;;
esac
[[ -z "$(cat)" ]] || exit 9
out=/dev/stdout model=none
while [[ $# -gt 1 ]]; do
  case "$1" in -o) out="$2" ;; -m | --model) model="$2" ;; esac
  shift
done
packet="$(grep -oE '[^ ]+/packet\.md' <<< "$1")"
id="$(sed -n '$s/^End of packet //p' "$packet")"
[[ -n "$id" && "$1" != *"$id"* ]] || exit 9
echo "$1" > "${packet%/*}/prompt"
[[ "$tool" == agy ]] || { echo 'model: stub-codex'; cat "$packet"; } >&2
case "$STUB $tool" in
  "ok codex") printf -- '- status 429, model %s\n\nPacket: %s\n' "$model" "$id" > "$out" ;;
  "ok agy")
    echo 'I1229 20:20:35.429 started' >&2
    printf '{"status":"SUCCESS","response":"- status 429, model %s\\n\\nPacket: %s"}\n' "$model" "$id" ;;
  "idonly codex") printf 'Packet: %s\n\n' "$id" > "$out" ;;
  "oneline codex") printf 'No blocking issues. Packet: %s\n' "$id" > "$out" ;;
  "idonly agy") printf '{"status":"SUCCESS","response":"**Packet**: %s\\n"}\n' "$id" ;;
  "off codex") echo 'Packet: unavailable' > "$out" ;;
  "off agy") echo '{"status":"SUCCESS","response":"I will read the packet first."}' ;;
  "quota codex") echo "ERROR: You've hit your usage limit." >&2; exit 1 ;;
  "quota agy")
    echo '{"status":"ERROR","response":"","error":"interrupted"}'
    echo 'AGY_ERROR: {"short_error":"RESOURCE_EXHAUSTED (code 429)"}' >&2
    exit 1 ;;
  "fail codex") echo 'ERROR: stream disconnected' >&2; exit 1 ;;
  "fail agy")
    echo 'I1229 20:20:35.429 started' >&2
    echo '{"status":"ERROR","response":"","error":"invalid model selection"}'
    exit 1 ;;
  "crash codex") exit 1 ;;
  "empty codex") : > "$out" ;;
  "empty agy")
    echo '{"status":"SUCCESS","response":"","denied_actions":[{"action":"command"}]}'
    printf '\nagy: no output produced\n' >&2 ;;
  hang*) exec sleep 20 ;;
esac
STUB
  chmod +x "$tmp/stubs/codex"
  cp "$tmp/stubs/codex" "$tmp/stubs/agy"
}

# A changed repo whose brief quotes a quota error, which must not count as the CLI's own.
review_repo() {
  command -v jq > /dev/null || skip "no jq"
  new_repo
  printf 'x = 2\n' > calc.py
  printf 'new\n' > untracked
  mkdir sub
  printf 'Goal: x is 1.\nERROR: 429 RESOURCE_EXHAUSTED usage limit reached\n' > sub/brief.md
}

# ext <stub behaviour> <codex|agy> [arguments]: sets out, rc, first (exit code and status line) and run.
ext() {
  rc=0
  out="$(PATH="$tmp/stubs:$PATH" STUB="$1" "$scripts/ext-review.sh" "$2" --brief "$top/sub/brief.md" "${@:3}" \
    <<< "stray input")" || rc=$?
  first="$rc ${out%%$'\n'*}"
  run="$(sed -n 's/^answer: \(.*\)\/answer.md$/\1/p' <<< "$out")"
}

test_ext_ok() {
  review_repo
  cd sub
  local tool packet
  for tool in codex agy; do
    ext ok "$tool" --from HEAD
    is "$first" "0 OK"
    has "$(cat "$run/answer.md")" "- status 429"
    packet="$(cat "$run/packet.md")"
    is "${packet%%$'\n'*}" "Goal: x is 1."
    has "$packet" "+x = 2"
    has "$packet" "+++ b/untracked"
  done
}

test_ext_models() {
  review_repo
  ext ok agy
  has "$out" "model: gemini-4-neon-xhigh"
  ORC_AGY_MODEL=from-env ext ok agy
  has "$out" "model: from-env"
  has "$(cat "$run/answer.md")" "model from-env"
  ext ok codex
  has "$out" "model: stub-codex"
  ext ok codex --model other
  has "$out" "model: other"
  has "$(cat "$run/answer.md")" "model other"
}

test_ext_prompt_gives_the_line_count() {
  review_repo
  ext ok codex --from HEAD
  has "$(cat "$run/prompt")" "packet.md has $(wc -l < "$run/packet.md" | tr -d ' ') lines."
}

test_ext_scope_line() {
  review_repo
  ext ok codex --from HEAD
  has "$out" "scope: $top $(git rev-parse --short HEAD)..$(git rev-parse --short "$("$scripts/snapshot.sh")"), 3 files"
  ext ok codex --doc sub/brief.md
  has "$out" "scope: $top sub/brief.md"
  ext ok codex
  has "$out" "scope: $top question only"
}

test_ext_ignores_diff_config() {
  review_repo
  git config diff.relative true
  git config diff.noprefix true
  cd sub
  ext ok codex --from HEAD
  has "$(cat "$run/packet.md")" "+x = 2"
  has "$(cat "$run/packet.md")" "+++ b/untracked"
  has "$out" ", 3 files"
}

test_ext_range_and_doc() {
  review_repo
  git add calc.py
  git commit -qm two
  ext ok codex --from HEAD~1 --to HEAD
  has "$(cat "$run/packet.md")" "+x = 2"
  lacks "$(cat "$run/packet.md")" "untracked"
  ext ok codex --doc untracked
  has "$(cat "$run/packet.md")" $'untracked\n\nnew\n'
  ext ok codex --from "" 2> /dev/null
  is "$rc" 2
  ext ok codex --from HEAD --to HEAD 2> err
  is "$rc $out" "2 "
  has "$(cat err)" "no changes between HEAD and HEAD"
  ext ok codex --from no-such-ref 2> /dev/null
  [[ $rc -ne 0 ]] || { echo "exit 0"; exit 1; }
  lacks "$out" OK
  : > sub/brief.md
  ext ok codex --from HEAD 2> err
  is "$rc $out" "2 "
  has "$(cat err)" "missing or empty: $top/sub/brief.md"
}

test_ext_off_target() {
  review_repo
  local tool
  for tool in codex agy; do
    ext off "$tool"
    is "${first%%:*}" "5 OFF_TARGET"
  done
}

test_ext_quota() {
  review_repo
  ext quota codex
  is "$first" "4 QUOTA: ERROR: You've hit your usage limit."
  ext quota agy
  is "$first" '4 QUOTA: AGY_ERROR: {"short_error":"RESOURCE_EXHAUSTED (code 429)"}'
}

test_ext_unavailable() {
  review_repo
  out="$(PATH="$tmp/none" "$BASH" "$scripts/ext-review.sh" codex --brief sub/brief.md)" || rc=$?
  is "$rc ${out%%$'\n'*}" "3 UNAVAILABLE: codex is not on PATH"
  ext fail codex
  is "$first" "3 UNAVAILABLE: codex exited with 1: ERROR: stream disconnected"
  ext fail agy
  is "$first" "3 UNAVAILABLE: agy exited with 1: invalid model selection"
  ext crash codex --from HEAD
  has "$first" "3 UNAVAILABLE: codex exited with 1: see "
  ext empty codex
  has "$first" "3 UNAVAILABLE: empty answer: see "
  ext empty agy
  is "$first" "3 UNAVAILABLE: empty answer: agy: no output produced"
}

test_ext_id_without_an_answer() {
  review_repo
  local tool
  for tool in codex agy; do
    ext idonly "$tool"
    has "$first" "3 UNAVAILABLE: empty answer: see "
    has "$out" "answer: none"
  done
  ext oneline codex
  is "$first" "0 OK"
}

test_ext_timeout() {
  command -v timeout > /dev/null || command -v gtimeout > /dev/null || skip "no timeout or gtimeout"
  review_repo
  local tool
  for tool in codex agy; do
    ext hang "$tool" --timeout 1
    is "$first" "3 UNAVAILABLE: timed out after 1s"
  done
}

test_ext_parallel_runs() {
  review_repo
  (ext ok codex --from HEAD; echo "$run" > 1) &
  (ext ok codex --from HEAD; echo "$run" > 2) &
  wait
  [[ "$(cat 1)" != "$(cat 2)" ]] || { echo "both runs used $(cat 1)"; exit 1; }
  local n
  for n in 1 2; do
    run="$(cat $n)"
    is "$(ls "$run" | tr '\n' ' ')" "answer.md packet.md prompt stderr stdout "
    has "$(cat "$run/answer.md")" "Packet: $(sed -n '$s/^End of packet //p' "$run/packet.md")"
  done
}

test_ext_leaves_the_tree_alone() {
  review_repo
  local status tree
  status="$(git status --porcelain)"
  tree="$("$scripts/snapshot.sh")"
  ext ok codex --from HEAD
  is "$first" "0 OK"
  is "$(git status --porcelain)" "$status"
  is "$("$scripts/snapshot.sh")" "$tree"
}

# --- list-page.sh

good_list() {
  command -v jq > /dev/null || skip "no jq"
  cat > good.json <<'JSON'
{"id": "a", "title": "Ship </script> & \"go\" %DATA%", "result": "It works.", "conversation": "claude --resume 1",
 "summary": [{"title": "Done", "short": ["One line."], "long": ["All <!--<script> of it."]}],
 "steps": [
  {"id": "merge", "title": "Merge", "run": "git push origin <branch> && echo '$&'", "expect": "Merged", "fail": [{"if": "Red", "then": "Rerun"}]},
  {"id": "tell", "title": "Tell", "do": "Post it.", "expect": "A post", "fail": [{"if": "No access", "then": "Ask"}]}]}
JSON
}

test_list_page() {
  good_list
  is "$("$scripts/list-page.sh" good.json)" "$PWD/good.html"
  has "$(cat good.html)" "<title>Ship &lt;/script&gt; &amp; &quot;go&quot; %DATA%</title>"
  sed -n '/id="data">$/{n;p;}' good.html > data
  is "$(jq -cS . data)" "$(jq -cS . good.json)"
  lacks "$(cat data)" "<"
  is "$(grep -c '</script>' good.html)" "$(grep -c '</script>' "$ROOT/skills/list/page.html")"
}

# refused <jq edit of the good list> <expected message>
refused() {
  local rc=0
  jq "$1" good.json > bad.json
  "$scripts/list-page.sh" bad.json > out 2> err || rc=$?
  is "$rc $(cat out) $(cat err)" "1  list-page: $2"
  [[ ! -e bad.html ]] || { echo "wrote a page for: $1"; exit 1; }
}

test_list_bad_data() {
  good_list
  refused 'del(.result)' "result is missing or not text"
  refused '.summary = []' "summary is missing or empty"
  refused 'del(.steps)' "steps is missing or empty"
  refused 'del(.summary[0].long)' "summary entry 1: long is missing or not a list of texts"
  refused 'del(.steps[1].expect)' "step tell: expect is missing or not text"
  refused 'del(.steps[1].do)' "step tell: do and run are both missing"
  refused '.steps[0].fail = []' "step merge: fail has no branch"
  refused '.steps[0].carefull = "x"' "step merge: carefull is not a known field"
  refused '.steps[0].done = "true"' "step merge: done is not true or false"
  refused '.steps[0].fail[0].runn = "x"' "step merge: fail branch 1: runn is not a known field"
  refused '.summary[0].flwo = ["x"]' "summary entry 1: flwo is not a known field"
  refused 'del(.steps[0].fail[0].then)' "step merge: fail branch 1: then is missing or not text"
  refused 'del(.steps[1].id)' "step 2: id is missing or not text"
  refused '.steps[1].id = "merge"' "step merge: 2 steps have this id"
  refused 'del(.steps[].expect)' "step merge: expect is missing or not text
list-page: step tell: expect is missing or not text"
}

test_list_not_json() {
  good_list
  local rc=0
  printf '{"id": "a",\n "steps": [}\n' > bad.json
  "$scripts/list-page.sh" bad.json > out 2> err || rc=$?
  is "$rc $(cat out) $(wc -l < err | tr -d ' ')" "1  1"
  has "$(cat err)" "list-page: not valid JSON"
  [[ ! -e bad.html ]] || { echo "wrote a page"; exit 1; }
  rc=0
  "$scripts/list-page.sh" 2> /dev/null || rc=$?
  is "$rc" 2
}

# --- agents, skills and mirrors

copy_with_mirrors() {
  cp -R "$ROOT/.claude-plugin" "$ROOT/agents" "$ROOT/skills" "$ROOT/scripts" .
  scripts/sync-mirrors.sh > /dev/null
}

test_files_strict_yaml() {
  python3 -c 'import yaml' 2> /dev/null || skip "no python3 with PyYAML"
  copy_with_mirrors
  python3 - agents/*.md skills/*/SKILL.md generated/*/agents/*.md generated/skills/*/SKILL.md <<'PY'
import sys, yaml
bad = 0
for path in sys.argv[1:]:
    try:
        meta = yaml.safe_load(open(path, encoding="utf-8").read().split("---\n")[1])
        assert meta["name"] and meta["description"], "name or description is empty"
        assert "Bash" not in meta.get("tools", "") or "Write" in meta["tools"], "Bash without Write leads to long heredocs"
    except Exception as error:
        bad = 1
        print(f"{path}: {error}")
sys.exit(bad)
PY
}

test_files_codex_toml() {
  python3 -c 'import yaml, tomllib' 2> /dev/null || skip "no python3 with PyYAML and tomllib"
  copy_with_mirrors
  python3 - <<'PY'
import pathlib, tomllib, yaml
sources = {p.stem: p for p in pathlib.Path("agents").glob("*.md") if p.stem != "codex-reviewer"}
mirrors = {p.stem: p for p in pathlib.Path("generated/codex/agents").glob("*.toml")}
assert len(mirrors) == len(sources), sorted(mirrors)
for name, source in sources.items():
    meta = yaml.safe_load(source.read_text(encoding="utf-8").split("---\n")[1])
    mirror = "orc_" + name.replace("codex-trimmer", "trimmer").replace("-", "_")
    agent = tomllib.loads(mirrors[mirror].read_text(encoding="utf-8"))
    assert agent["name"] == mirror, mirror
    assert agent["description"] == meta["description"], f"{mirror}: description differs from {source}"
    assert agent["model_reasoning_effort"] == meta["effort"], f"{mirror}: effort differs from {source}"
    assert "sandbox_mode" not in agent, f"{mirror}: Codex ignores sandbox_mode in agent files"
PY
}

test_files_agy_plugin() {
  python3 -c 'import yaml' 2> /dev/null || skip "no python3 with PyYAML"
  copy_with_mirrors
  python3 - <<'PY'
import json, pathlib, yaml
names = {"Read": "read_file", "Glob": "read_file", "Grep": "read_file", "Edit": "edit_file", "Write": "write_file", "Bash": "run_command"}
meta = lambda path: yaml.safe_load(path.read_text(encoding="utf-8").split("---\n")[1])
sources = [p for p in pathlib.Path("agents").glob("*.md") if p.stem != "agy-reviewer"]
plugin = pathlib.Path("generated/agy")
assert json.loads((plugin / "plugin.json").read_text())["version"] == json.loads(pathlib.Path(".claude-plugin/plugin.json").read_text())["version"]
assert len(list((plugin / "agents").iterdir())) == len(sources)
for source in sources:
    agent = meta(plugin / "agents" / f"orc-{source.name}")
    tools = {names[tool] for tool in meta(source)["tools"].split(", ")}
    assert agent["name"] == f"orc-{source.stem}", agent
    assert isinstance(agent["tools"], list), agent
    assert set(agent["tools"]) - {"manage_task"} == tools, agent
    assert agent["subagent"] is True and agent["mainAgent"] is False, agent
PY
}

test_files_plugin_validate() {
  command -v claude > /dev/null || skip "no claude"
  claude plugin validate --strict "$ROOT"
}

# --- install.sh

# A copy of Orc, an empty home, and a PATH with only stub tools and the commands the scripts need.
# The stubs write their calls to home/calls. FAIL names the one that fails.
new_install() {
  command -v jq > /dev/null || skip "no jq"
  mkdir "R&D #1"
  cd "R&D #1"
  root="$PWD"
  mkdir bin home
  export HOME="$root/home" GAZAY_PI_DIR="$root/gazay-pi"
  unset CODEX_HOME PI_CODING_AGENT_DIR
  cp -R "$ROOT/.claude-plugin" "$ROOT/agents" "$ROOT/skills" "$ROOT/scripts" "$ROOT/install.sh" .
  version="$(jq -r .version .claude-plugin/plugin.json)"
  local name
  for name in bash env awk sed tr cat grep basename dirname readlink mkdir rm rmdir ln touch sort git; do
    ln -s "$(type -P "$name")" "bin/$name"
  done
  cat > bin/claude <<'STUB'
#!/usr/bin/env bash
tool="${0##*/}"
echo "$tool $*" >> "$HOME/calls"
if [[ "$tool" == "${FAIL:-}" ]]; then echo "$tool: no network"; exit 1; fi
case "$tool $*" in
  "claude plugin install orc@claude-skills") touch "$HOME/claude-orc" ;;
  "agy plugin install "*/generated/agy) touch "$HOME/agy-orc" ;;
  "claude plugin list")
    [[ ! -e "$HOME/claude-orc" ]] || echo "  > orc@claude-skills"
    [[ ! -e "$HOME/claude-other" ]] || cat "$HOME/claude-other" ;;
  "agy plugin list") [[ ! -e "$HOME/agy-orc" ]] || echo "- orc (enabled, 0.4.0)" ;;
  "claude plugin marketplace add "* | "claude plugin update orc@claude-skills") ;;
  "pi list") [[ ! -e "$HOME/pi-orc" ]] || printf 'User packages:\n  ../../orc\n    %s\n' "$(cat "$HOME/pi-orc")" ;;
  "pi remove "*) rm "$HOME/pi-orc" ;;
  *) echo "unexpected: $tool $*"; exit 9 ;;
esac
STUB
  chmod +x bin/claude
  for name in codex agy pi; do cp bin/claude "bin/$name"; done
}

# installs [variable=value]: runs install.sh, sets out and rc
installs() {
  rc=0
  : > "$HOME/calls"
  out="$(env PATH="$root/bin" "$@" ./install.sh 2>&1)" || rc=$?
}

test_install_and_update() {
  new_install
  mkdir -p gazay-pi/agent/extensions/subagent gazay-pi/agent/agents home/.pi/agent/agents pi/skills codex/agents
  touch gazay-pi/agent/extensions/subagent/{index,agents}.ts gazay-pi/agent/agents/{scout,mine}.md
  printf 'mine\n' > home/.pi/agent/agents/mine.md
  ln -s "$root" home/orc
  echo "$HOME/orc" > home/pi-orc

  installs
  is "$rc $out" "0 Claude Code   installed, $version
Codex         installed, $version
Gemini (agy)  installed, $version
Pi            installed, $version

Start a new session. In Claude Code type /orc:run <task>; in the other tools ask for Orc."
  is "$(cat home/calls)" "claude plugin list
claude plugin marketplace add $root
claude plugin install orc@claude-skills
agy plugin list
agy plugin install $root/generated/agy
pi list
pi remove $HOME/orc"
  is "$(readlink home/.agents/skills/orc)" "$root/generated/skills/orc"
  is "$(ls home/.codex/agents | wc -l | tr -d ' ')" 8
  is "$(readlink home/.codex/agents/orc_worker.toml)" "$root/generated/codex/agents/orc_worker.toml"
  is "$(readlink home/.pi/agent/agents/orc-worker.md)" "$root/generated/pi/agents/orc-worker.md"
  is "$(readlink home/.pi/agent/agents/scout.md)" "$root/gazay-pi/agent/agents/scout.md"
  is "$(cat home/.pi/agent/agents/mine.md)" mine
  [[ -e home/.pi/agent/extensions/subagent/index.ts ]]
  has "$(cat generated/skills/orc/SKILL.md)" "    $root/scripts/list-page.sh"
  [[ ! -e pi && ! -e codex ]] || { echo "the old generated folders are still there"; exit 1; }

  installs
  is "$rc $(grep -c "updated, $version" <<< "$out")" "0 4"
  is "$(cat home/calls)" "claude plugin list
claude plugin marketplace add $root
claude plugin update orc@claude-skills
agy plugin list
agy plugin install $root/generated/agy
pi list"
}

test_install_missing_or_failing_tool() {
  new_install
  rm bin/pi
  installs
  is "$rc" 0
  has "$out" "Pi            not found, skipped"

  installs FAIL=agy
  is "$rc $out" "1 Claude Code   updated, $version
Codex         updated, $version
Gemini (agy)  failed:
  agy: no network
Pi            not found, skipped

Fix what failed, then run the installer again."
  installs FAIL=claude
  is "$rc" 1
  has "$out" "  claude: no network"
  has "$out" "Gemini (agy)  updated, $version"

  rm bin/codex bin/agy
  rm -r home/.agents
  installs
  is "$rc" 0
  [[ ! -e home/.agents ]] || { echo "linked the skill for Claude Code alone"; exit 1; }
}

test_install_leaves_another_marketplace_alone() {
  new_install
  echo "  > other@claude-skills-extra" > home/claude-other
  installs
  is "$rc" 0
  has "$out" "Claude Code   installed, $version"
  installs
  has "$out" "Claude Code   updated, $version"

  rm -r home
  mkdir home
  echo "  > my-orc@claude-skills" > home/claude-other
  installs
  is "$rc $(grep claude home/calls)" "1 claude plugin list"
  has "$out" "Claude Code   failed:
  You have plugins from another marketplace named claude-skills"
  has "$out" "Codex         installed, $version"
}

test_install_old_and_foreign_files() {
  new_install
  mkdir -p home/.agents/skills home/.codex/skills home/.codex/agents
  ln -s /elsewhere/orc/codex/skills/orc home/.agents/skills/orc
  ln -s /elsewhere/orc/codex/skills/orc home/.codex/skills/orc
  ln -s /elsewhere/orc/codex/agents/orc_worker.toml home/.codex/agents/orc_worker.toml
  installs
  is "$rc" 0
  has "$out" "Codex         updated, $version"
  is "$(readlink home/.agents/skills/orc)" "$root/generated/skills/orc"
  is "$(readlink home/.codex/agents/orc_worker.toml)" "$root/generated/codex/agents/orc_worker.toml"
  is "$(ls home/.codex/skills)" ""

  rm home/.agents/skills/orc home/.codex/agents/orc_worker.toml
  ln -s /elsewhere/skills/orc home/.agents/skills/orc
  ln -s /elsewhere/skills/orc home/.codex/skills/orc
  installs
  is "$rc" 1
  has "$out" "Shared skill  failed:
  $HOME/.agents/skills/orc exists and isn't Orc's. Move it away, then run the installer again."
  has "$out" "Gemini (agy)  updated, $version"
  is "$(readlink home/.agents/skills/orc)" /elsewhere/skills/orc
  is "$(readlink home/.codex/skills/orc)" /elsewhere/skills/orc

  rm home/.codex/agents/orc_worker.toml
  printf 'mine\n' > home/.codex/agents/orc_worker.toml
  installs
  has "$out" "Codex         failed:
  $HOME/.codex/agents/orc_worker.toml exists and isn't Orc's."
  is "$(cat home/.codex/agents/orc_worker.toml)" mine
}

test_install_from_curl() {
  new_install
  local name place="$HOME/.local/share/orc"
  for name in tar gzip mktemp mv cp; do ln -s "$(type -P "$name")" "bin/$name"; done
  rm bin/git
  mkdir orc-master
  cp -R .claude-plugin agents skills scripts install.sh orc-master
  tar -czf "$HOME/orc.tar.gz" orc-master
  printf '#!/usr/bin/env bash\n[[ -z "${OFFLINE:-}" ]] || exit 6\ncp "$HOME/orc.tar.gz" "$3"\n' > bin/curl
  chmod +x bin/curl
  pipes() { rc=0; out="$(env PATH="$root/bin" "$@" bash < install.sh 2>&1)" || rc=$?; }
  echo "$root" > home/pi-orc

  pipes
  is "$rc" 0
  has "$(cat home/calls)" "pi remove $root"
  has "$out" "Claude Code   installed, $version"
  has "$out" "Install git too"
  is "$(readlink home/.agents/skills/orc)" "$place/generated/skills/orc"

  mkdir "$place/old"
  touch "$place/old/file"
  chmod 555 "$place/old"
  pipes
  chmod -R u+w home
  is "$rc $(grep -c " updated" <<< "$out")" "0 4"
  [[ ! -e "$place/old" ]] || { echo "kept a file of the old version"; exit 1; }
  rm -rf home/.local/share/orc.*

  pipes OFFLINE=1
  is "$rc $out" "1 Orc could not be downloaded, and nothing was changed. Run the same line again."
  is "$(ls home/.local/share)" orc
  [[ -f "$place/install.sh" ]]

  mkdir "$place/.git"
  pipes
  is "$rc" 1
  has "$out" "$place exists and isn't a copy this installer made."
  [[ -d "$place/.git" ]]
}

test_install_one_skill_folder_for_both() {
  new_install
  mkdir -p home/.codex/skills home/.agents
  ln -s ../.codex/skills home/.agents/skills
  ln -s /elsewhere/orc/codex/skills/orc home/.codex/skills/orc
  local n
  for n in 1 2; do
    installs
    is "$rc" 0
    is "$(readlink home/.agents/skills/orc)" "$root/generated/skills/orc"
  done
}

make_stubs
cases="$(declare -F | sed -n 's/^declare -f test_//p')"
for name in $cases; do
  mkdir "$tmp/$name"
  (set -e; cd "$tmp/$name"; "test_$name") > "$tmp/$name.log" 2>&1 &
  echo $! > "$tmp/$name.pid"
done

passed=0 failed=0 skipped=0
for name in $cases; do
  rc=0
  wait "$(cat "$tmp/$name.pid")" || rc=$?
  case $rc in
    0) passed=$((passed + 1)); echo "ok    $name" ;;
    77) skipped=$((skipped + 1)); echo "SKIP  $name: $(cat "$tmp/$name.log")" ;;
    *) failed=$((failed + 1)); echo "FAIL  $name"; sed 's/^/      /' "$tmp/$name.log" ;;
  esac
done
echo "$passed passed, $failed failed, $skipped skipped"
[[ $failed -eq 0 ]]
