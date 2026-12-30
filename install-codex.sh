#!/usr/bin/env bash
# Installs the generated Codex copy of Orc: the orc skill and the orc_* agents.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"

"$ROOT/scripts/sync-mirrors.sh"

link="$HOME/.agents/skills/orc"
old_link="$CODEX_HOME/skills/orc" # deprecated by Codex, used by Orc before 0.4
is_ours() { [[ -L "$1" && "$(readlink "$1")" == */codex/skills/orc ]]; }

if [[ -e "$link" || -L "$link" ]] && ! is_ours "$link"; then
  echo "$link exists and isn't Orc's. Move it away, then run this script again." >&2
  exit 1
fi

mkdir -p "$HOME/.agents/skills" "$CODEX_HOME/agents"
# Remove before linking: both folders can be the same place.
if is_ours "$old_link"; then rm "$old_link"; fi
ln -sfn "$ROOT/codex/skills/orc" "$link"
for agent in "$ROOT"/codex/agents/*.toml; do
  ln -sf "$agent" "$CODEX_HOME/agents/$(basename "$agent")"
done

echo "Installed Orc for Codex (skill: orc, agents: orc_*)."
