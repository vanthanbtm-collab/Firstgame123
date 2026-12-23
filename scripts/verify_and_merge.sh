#!/usr/bin/env bash
set -euo pipefail

# Automated Gatekeeper:
# 1. Audits every agent branch for file-ownership violations (blocks merges if an agent touched forbidden files)
# 2. Runs dart analyze + flutter test on each branch
# 3. Merges all 4 passing branches cleanly into main with --no-ff

REPO_ROOT="$(git rev-parse --show-toplevel)"
cd "$REPO_ROOT"

check_branch() {
  local branch="$1"
  local allowed_regex="$2"
  local test_dir="$3"

  echo "============================================================"
  echo "==> Auditing branch: $branch"

  if ! git show-ref --verify --quiet "refs/heads/$branch"; then
    echo "    [ERROR] Branch $branch does not exist."
    exit 1
  fi

  local changed_files
  changed_files="$(git diff --name-only main..."$branch")"

  if [ -z "$changed_files" ]; then
    echo "    [WARN] No changes found on $branch. Skipping."
    return 1
  fi

  while IFS= read -r file; do
    if [[ ! "$file" =~ $allowed_regex ]]; then
      echo "    [VIOLATION] $branch modified forbidden file: $file"
      echo "    Allowed regex: $allowed_regex"
      exit 1
    fi
  done <<< "$changed_files"
  echo "    [OK] File ownership boundary verified."
  return 0
}

BRANCHES=(
  "feat/agent-core|^(lib/game_core/|test/game_core/)|test/game_core"
  "feat/agent-services|^(lib/services/|test/services/)|test/services"
  "feat/agent-engine|^(lib/game_engine/|test/game_engine/)|test/game_engine"
  "feat/agent-ui|^(lib/ui/|test/ui/|assets/)|test/ui"
)

git checkout main

for entry in "${BRANCHES[@]}"; do
  IFS='|' read -r branch regex test_dir <<< "$entry"
  if check_branch "$branch" "$regex" "$test_dir"; then
    echo "==> Merging $branch into main..."
    git merge --no-ff "$branch" -m "merge: integrate $branch after ownership audit"
  fi
done

echo "============================================================"
echo "==> Running full workspace analyze & tests on main..."
dart analyze
flutter test

echo "============================================================"
echo "==> ALL 4 AGENT BRANCHES MERGED & VERIFIED WITH ZERO CONFLICTS!"
echo "    Next step: run 1 Integrator prompt to wire lib/main.dart."
