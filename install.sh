#!/usr/bin/env bash
# Installs or updates Orc for each supported tool on PATH: Claude Code, Codex, Gemini (agy) and Pi.
# Runs from a clone, or alone from curl. Then it downloads the rest first, without git.
set -uo pipefail

downloaded="$HOME/.local/share/orc"

# is_orc <folder>: is it a copy of Orc?
is_orc() { grep -qs '"name": "orc"' "$1/.claude-plugin/plugin.json"; }

download() {
  local new
  if [[ -e "$downloaded/.git" ]] || { [[ -e "$downloaded" ]] && ! is_orc "$downloaded"; }; then
    echo "$downloaded exists and isn't a copy this installer made. Move it away, then run the same line again."
    return 1
  fi
  mkdir -p "${downloaded%/*}"
  new="$(mktemp -d "$downloaded.XXXXXX")" || return 1
  if ! curl -fsSL -o "$new/orc.tar.gz" https://github.com/gazay/orc/archive/refs/heads/master.tar.gz ||
     ! tar -xzf "$new/orc.tar.gz" --strip-components 1 -C "$new"; then
    rm -rf "$new"
    echo "Orc could not be downloaded, and nothing was changed. Run the same line again."
    return 1
  fi
  rm "$new/orc.tar.gz"
  if [[ -e "$downloaded" || -L "$downloaded" ]]; then mv "$downloaded" "$new.old" || return 1; fi
  mv "$new" "$downloaded" || return 1
  rm -rf "$new.old" || echo "The old version could not be deleted: $new.old"
}

if [[ -z "${BASH_SOURCE[0]:-}" || ! -f "$(dirname "${BASH_SOURCE[0]}")/scripts/sync-mirrors.sh" ]]; then
  download || exit 1
  exec bash "$downloaded/install.sh"
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
codex_home="${CODEX_HOME:-$HOME/.codex}"
pi_dir="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
gazay_pi="${GAZAY_PI_DIR:-$HOME/code/gazay-pi}/agent"
version="$(sed -n 's/.*"version": "\([^"]*\)".*/\1/p' "$ROOT/.claude-plugin/plugin.json")"

# ours <path>: is it a link that this or an earlier Orc made, maybe from another folder?
ours() {
  [[ -L "$1" ]] || return 1
  case "$(readlink "$1")" in
    */generated/skills/orc | */codex/skills/orc) ;;
    */codex/agents/orc_*.toml | */pi/agents/orc-*.md) ;;
    *) return 1 ;;
  esac
}

# link <target> <place>
link() {
  if [[ -e "$2" || -L "$2" ]] && ! ours "$2"; then
    echo "$2 exists and isn't Orc's. Move it away, then run the installer again."
    return 1
  fi
  mkdir -p "$(dirname "$2")"
  ln -sfn "$1" "$2"
}

# list <command...>: puts its output in listed, and prints it if the command fails
list() { listed="$("$@")" || { echo "$listed"; return 1; }; }

# Each install_* function below prints its result as the last line.

install_claude() {
  local plugins
  list claude plugin list
  plugins="$(sed -n 's/^.* \([^ ]*\)@claude-skills$/\1/p' <<< "$listed" | sort -u)"
  if [[ -n "$plugins" && "$plugins" != orc ]]; then
    echo "You have plugins from another marketplace named claude-skills, and Orc would replace it."
    return 1
  fi
  # Also moves an earlier registration of Orc from another folder to this one.
  claude plugin marketplace add "$ROOT"
  if [[ "$plugins" == orc ]]; then
    claude plugin update orc@claude-skills
    echo updated
  else
    claude plugin install orc@claude-skills
    echo installed
  fi
}

install_codex() {
  local file result=installed
  if ours "$codex_home/agents/orc_worker.toml"; then result=updated; fi
  for file in "$ROOT"/generated/codex/agents/*.toml; do
    link "$file" "$codex_home/agents/$(basename "$file")"
  done
  echo "$result"
}

install_agy() {
  local result=installed
  list agy plugin list
  if [[ "$listed" == *"- orc "* ]]; then result=updated; fi
  agy plugin install "$ROOT/generated/agy"
  echo "$result"
}

install_pi() {
  local file place result=installed
  if ours "$pi_dir/agents/orc-worker.md"; then result=updated; fi
  for file in "$ROOT"/generated/pi/agents/*.md; do
    link "$file" "$pi_dir/agents/$(basename "$file")"
  done

  # Orc before 0.5 was a Pi package, maybe in another folder than this one.
  list pi list
  while read -r place; do
    if [[ "$place" == /* ]] && is_orc "$place"; then pi remove "$place" < /dev/null || true; fi
  done <<< "$listed"

  # gazay-pi has the subagent tool and some general agents. Files that are already there stay.
  for file in "$gazay_pi"/extensions/subagent/{index,agents}.ts "$gazay_pi"/agents/*.md; do
    place="$pi_dir/${file#"$gazay_pi"/}"
    if [[ -f "$file" && ! -e "$place" && ! -L "$place" ]]; then
      mkdir -p "$(dirname "$place")"
      ln -s "$file" "$place"
    fi
  done
  if [[ ! -e "$pi_dir/extensions/subagent/index.ts" ]]; then result="$result without the subagent tool"; fi
  echo "$result"
}

install_skill() {
  # Orc before 0.4 linked its skill here. Remove before linking: both folders can be the same place.
  if ours "$codex_home/skills/orc"; then rm "$codex_home/skills/orc"; fi
  link "$ROOT/generated/skills/orc" "$HOME/.agents/skills/orc"
}

# run <function>: sets out and rc. Call it plainly: inside "if" or "||" bash ignores set -e.
run() {
  out="$(set -e; "$1" 2>&1 < /dev/null)"
  rc=$?
}

found=0 failed=0

# report <name> <result>
report() {
  if [[ $rc -eq 0 ]]; then
    printf '%-13s %s\n' "$1" "$2"
  else
    failed=1
    printf '%-13s failed:\n' "$1"
    sed 's/^/  /' <<< "$out"
  fi
}

# setup <name> <command>
setup() {
  if ! command -v "$2" > /dev/null; then printf '%-13s not found, skipped\n' "$1"; return; fi
  found=1
  [[ "$2" == claude ]] || needs_skill=1
  run "install_$2"
  report "$1" "${out##*$'\n'}, $version"
}

"$ROOT/scripts/sync-mirrors.sh" || exit 1

needs_skill=0
setup "Claude Code" claude
setup Codex codex
setup "Gemini (agy)" agy
setup Pi pi
if [[ $needs_skill -eq 1 ]]; then
  run install_skill
  [[ $rc -eq 0 ]] || report "Shared skill" ""
fi

echo
if [[ $failed -eq 1 ]]; then
  echo "Fix what failed, then run the installer again."
elif [[ $found -eq 1 ]]; then
  echo "Start a new session. In Claude Code type /orc:run <task>; in the other tools ask for Orc."
  command -v git > /dev/null || echo "Install git too: Orc needs it in your project to build and review changes."
else
  echo "Install Claude Code, Codex, agy or Pi first, then run the installer again."
fi
exit "$failed"
