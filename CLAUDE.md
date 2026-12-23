# StarPath: Arrow Escape — Multi-Agent Engineering Rules

> **Target**: Flutter + Flame 2D Zen Dark-Mode Constellation Puzzle (iOS & Android, Tier-1 English-first).
> **Hardware Context**: MacBook Pro 16" M1 Pro (16GB RAM, 512GB SSD). Prefer `dart test` / `flutter test` over launching emulators during parallel agent runs.

## 1. Zero-Conflict File Ownership Matrix (STRICTLY ENFORCED)

Every autonomous agent runs in its own `git worktree` and branch. **You MUST ONLY create, edit, or delete files inside your assigned paths.** Any edit outside your boundary will be rejected by `scripts/verify_and_merge.sh`.

| Agent | Git Branch | Exclusive Write Paths | Read-Only Shared Paths |
| :--- | :--- | :--- | :--- |
| **Orchestrator (Phase 0 & 2)** | `main` | `pubspec.yaml`, `lib/main.dart`, `lib/contracts/**`, `CLAUDE.md`, `AGENTS.md`, `docs/**`, `scripts/**` | All |
| **Agent 1: Core & Solver** | `feat/agent-core` | `lib/game_core/**`, `test/game_core/**` | `lib/contracts/**` |
| **Agent 2: Flame Engine** | `feat/agent-engine` | `lib/game_engine/**`, `test/game_engine/**` | `lib/contracts/**` |
| **Agent 3: Zen UI & Atlas** | `feat/agent-ui` | `lib/ui/**`, `test/ui/**`, `assets/**` | `lib/contracts/**` |
| **Agent 4: Monetization & Save** | `feat/agent-services` | `lib/services/**`, `test/services/**` | `lib/contracts/**` |

## 2. Hard Prohibitions (Never Violate)
1. **NEVER edit `pubspec.yaml`** inside a worker branch. All required packages are pre-installed in Phase 0 on `main`.
2. **NEVER edit `lib/contracts/game_contracts.dart`** inside a worker branch. If you think a contract field is missing, stop and log a short note in `BLOCKER.md` inside your own directory instead of mutating the shared contract.
3. **NEVER import another worker's implementation folder** (`lib/game_core/` must NOT import `flutter` or `flame`; `lib/ui/` must NOT import `lib/services/` implementations—depend ONLY on interfaces in `lib/contracts/game_contracts.dart`).
4. **NEVER hardcode live AdMob IDs** in source code. Always read via `--dart-define` with safe Google Test IDs as debug fallback.

## 3. Autonomous Self-Verification Gate (Before Committing)
Before marking your task complete, run:
```bash
dart format lib/<your_dir> test/<your_dir>
dart analyze lib/<your_dir> test/<your_dir>
flutter test test/<your_dir>
```
Only commit when analyzer warnings = 0 and 100% of your unit tests pass.
