#!/usr/bin/env bash
set -euo pipefail

PLUGIN_DIR="$(cd "$(dirname "$0")" && pwd)"
MARKETPLACE_NAME="claude-skills"
PLUGIN_NAME="orc"

# Check claude CLI is available
if ! command -v claude &>/dev/null; then
  echo "Error: 'claude' CLI not found. Install Claude Code first." >&2
  exit 1
fi

# Check if marketplace is already registered
if claude plugin marketplace list 2>&1 | grep -q "$MARKETPLACE_NAME"; then
  echo "Marketplace '$MARKETPLACE_NAME' already registered, updating..."
  claude plugin marketplace update "$MARKETPLACE_NAME"
else
  echo "Adding marketplace '$MARKETPLACE_NAME'..."
  claude plugin marketplace add "$PLUGIN_DIR"
fi

# Check if plugin is already installed
if claude plugin list 2>&1 | grep -q "$PLUGIN_NAME@$MARKETPLACE_NAME"; then
  echo "Plugin '$PLUGIN_NAME' already installed, updating..."
  claude plugin update "$PLUGIN_NAME"
else
  echo "Installing plugin '$PLUGIN_NAME'..."
  claude plugin install "$PLUGIN_NAME"
fi

echo ""
echo "Done. Restart Claude Code, then use: /orc:run <task>"
