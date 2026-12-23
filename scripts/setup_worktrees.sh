#!/usr/bin/env bash
set -euo pipefail

# macOS Bash 3.2+ compatible script.
# Creates 4 isolated Git Worktrees outside the main repo folder so 4 AI agents
# can code in parallel with ZERO file/index conflicts on MacBook Pro M1 Pro.

REPO_ROOT="$(git rev-parse --show-toplevel)"
PARENT_DIR="$(dirname "$REPO_ROOT")"

AGENTS=(
  "core|feat/agent-core"
  "engine|feat/agent-engine"
  "ui|feat/agent-ui"
  "services|feat/agent-services"
)

echo "==> Creating 4 isolated Git worktrees from main..."
for entry in "${AGENTS[@]}"; do
  IFS='|' read -r key branch <<< "$entry"
  wt_path="$PARENT_DIR/starpath-wt-$key"
  if [ -d "$wt_path" ]; then
    echo "    [skip] $wt_path already exists"
  else
    git worktree add -b "$branch" "$wt_path" main
    echo "    [ok]   $wt_path -> branch $branch"
  fi
done

echo ""
echo "==> Done! Launch autonomous AI agents in separate Terminal tabs:"
echo "    (Tip for 16GB M1 Pro: run 2 tabs at a time, or all 4 without Simulator open)"
echo ""
echo "  Tab 1 (Core):     cd $PARENT_DIR/starpath-wt-core     && claude -p "Follow agents/AGENT_1_CORE.md""
echo "  Tab 2 (Engine):   cd $PARENT_DIR/starpath-wt-engine   && claude -p "Follow agents/AGENT_2_ENGINE.md""
echo "  Tab 3 (UI):       cd $PARENT_DIR/starpath-wt-ui       && claude -p "Follow agents/AGENT_3_UI.md""
echo "  Tab 4 (Services): cd $PARENT_DIR/starpath-wt-services && claude -p "Follow agents/AGENT_4_MONETIZATION.md""
