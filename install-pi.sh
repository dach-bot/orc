#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PI_AGENT_DIR="${PI_AGENT_DIR:-$HOME/.pi/agent}"
GAZAY_PI_DIR="${GAZAY_PI_DIR:-$HOME/code/gazay-pi}"

if ! command -v pi >/dev/null 2>&1; then
  echo "pi command not found. Install Pi first, then run this script again." >&2
  exit 1
fi

"$ROOT/scripts/sync-mirrors.sh"

mkdir -p "$PI_AGENT_DIR/agents" "$PI_AGENT_DIR/extensions/subagent"

# Clean legacy Orc PI prompt-template install. Keep Orc agent definitions because the
# skill delegates to them through the subagent tool.
rm -f "$PI_AGENT_DIR/prompts/orc-run.md"

# Install/update subagent extension from gazay-pi when available. The Orc skill is
# skill-first, but it should delegate to isolated subagents whenever this tool is present.
if [[ -f "$GAZAY_PI_DIR/agent/extensions/subagent/index.ts" && -f "$GAZAY_PI_DIR/agent/extensions/subagent/agents.ts" ]]; then
  ln -sf "$GAZAY_PI_DIR/agent/extensions/subagent/index.ts" "$PI_AGENT_DIR/extensions/subagent/index.ts"
  ln -sf "$GAZAY_PI_DIR/agent/extensions/subagent/agents.ts" "$PI_AGENT_DIR/extensions/subagent/agents.ts"
else
  echo "Warning: gazay-pi subagent extension not found at $GAZAY_PI_DIR; leaving existing subagent extension as-is." >&2
fi

# Install generic gazay-pi agents if present; they are useful fallbacks for other skills.
if [[ -d "$GAZAY_PI_DIR/agent/agents" ]]; then
  for agent in "$GAZAY_PI_DIR"/agent/agents/*.md; do
    [[ -f "$agent" ]] && ln -sf "$agent" "$PI_AGENT_DIR/agents/$(basename "$agent")"
  done
fi

# Install Orc-specific agent aliases used by /skill:orc examples.
for agent in "$ROOT"/pi/agents/*.md; do
  [[ -f "$agent" ]] && ln -sf "$agent" "$PI_AGENT_DIR/agents/$(basename "$agent")"
done

# Reinstall package so Pi discovers the Orc skill.
pi remove "$ROOT" >/dev/null 2>&1 || true
pi install "$ROOT" >/dev/null

echo "Installed Orc for Pi as a skill package with subagent support. Use: /skill:orc <task>"
