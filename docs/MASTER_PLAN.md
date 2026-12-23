# MASTER PLAN — Autonomous Multi-Agent Build (StarPath: Arrow Escape)

## How Zero-Conflict Parallel AI Coding Works

Instead of letting 1 AI agent edit random files and break existing code, we split execution into **3 strict phases**:

### Phase 0: Freeze Contracts & Packages (You + 1 Lead Agent on `main` — 15 mins)
1. Create Flutter project (`flutter create --org com.zenstudio --platforms=ios,android star_arrow_escape`).
2. Install ALL packages once in `pubspec.yaml`:
   ```bash
   flutter pub add flame flame_audio google_mobile_ads purchases_flutter firebase_core firebase_analytics firebase_crashlytics shared_preferences
   ```
3. Copy `CLAUDE.md`, `AGENTS.md`, `lib/contracts/game_contracts.dart`, `agents/`, and `scripts/` into the repo and commit to `main`:
   ```bash
   git init && git add . && git commit -m "chore: phase 0 freeze contracts and dependencies"
   ```
4. Run `bash scripts/setup_worktrees.sh` to create **4 isolated Git Worktrees**.

### Phase 1: Parallel Autonomous Execution (4 Agents, 0 Conflicts — 1–2 hours)
Open Terminal tabs (on MacBook Pro M1 Pro 16GB RAM, run **2 agents at a time** or all 4 if not running any emulator/simulator!):
- **Tab 1 (`../starpath-wt-core`)**: Feed `agents/AGENT_1_CORE.md` → builds pure Dart generator, Kahn solver, 20 constellation masks, 500-seed unit tests.
- **Tab 2 (`../starpath-wt-engine`)**: Feed `agents/AGENT_2_ENGINE.md` → builds Flame 2D OLED Zen board, tap preview, smooth escape animations, star-connect glow.
- **Tab 3 (`../starpath-wt-ui`)**: Feed `agents/AGENT_3_UI.md` → builds HUD overlay, Star Atlas gallery, Daily Constellation calendar, Settings + Restore Purchases.
- **Tab 4 (`../starpath-wt-services`)**: Feed `agents/AGENT_4_MONETIZATION.md` → builds AdMob (with Test ID guard + 90s cooldown), RevenueCat Zen Pass, Firebase Analytics, local save.

Every agent runs its own `dart analyze` + `flutter test` loop until 100% green, then commits to its own branch.

### Phase 2: Automated Gatekeeper & Integration (10 mins)
1. From the main repo folder, run:
   ```bash
   bash scripts/verify_and_merge.sh
   ```
   This script automatically:
   - Verifies **zero file-ownership violations** on all 4 branches.
   - Runs `dart analyze` and `flutter test` on each branch.
   - Merges `feat/agent-core` → `feat/agent-services` → `feat/agent-engine` → `feat/agent-ui` cleanly into `main`.
2. Run **1 final Integrator prompt** on `main` to wire the 4 concrete classes together inside `lib/main.dart` (dependency injection) and verify `flutter run` on iOS Simulator / USB phone.

### Phase 3: Polish, Closed Test & Store Release
- Run `bash scripts/release_guard.sh` before every store build to guarantee real AdMob IDs are set and 5,000-level solver tests pass.
