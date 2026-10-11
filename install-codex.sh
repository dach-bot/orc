#!/usr/bin/env bash
# Installs the generated Codex copy of Orc: the orc skill and the orc_* agents.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"

"$ROOT/scripts/sync-mirrors.sh"

mkdir -p "$CODEX_HOME/skills" "$CODEX_HOME/agents"
rm -rf "$CODEX_HOME/skills/orc"
ln -s "$ROOT/codex/skills/orc" "$CODEX_HOME/skills/orc"
for agent in "$ROOT"/codex/agents/*.toml; do
  ln -sf "$agent" "$CODEX_HOME/agents/$(basename "$agent")"
done

echo "Installed Orc for Codex (skill: orc, agents: orc_*)."
