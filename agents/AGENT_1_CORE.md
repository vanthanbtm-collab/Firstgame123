# Mission Brief — Agent 1: Pure Dart Game Core & Kahn Solver

Read `CLAUDE.md` and `lib/contracts/game_contracts.dart` first.

## Your Exclusive Workspace
- Write ONLY inside: `lib/game_core/` and `test/game_core/`
- NEVER import `package:flutter/...` or `package:flame/...`
- NEVER edit `pubspec.yaml` or `lib/contracts/game_contracts.dart`

## Deliverables to Build Autonomously
1. `lib/game_core/rng.dart`: Deterministic `Mulberry32` + `fnv1a32` hash from `(levelNumber, seed)`.
2. `lib/game_core/shape_masks.dart`: 20 clean ASCII-grid `ShapeMask` definitions (10 Constellations like Orion, Ursa Major, Cassiopeia, Cygnus, Leo; 5 Landmarks like Eiffel Tower, Fuji, Pyramid; 5 Retro Icons) with `starNodes` and 1-sentence English `funFact`.
3. `lib/game_core/kahn_solver.dart`: Implements `ILevelSolver`:
   - `canArrowEscape(level, arrowId)`: raycast from arrow position in `direction` to board edge; returns `true` iff no uncleared arrow lies on the ray.
   - `solve(level)`: wave-by-wave Kahn's topological peel returning `isSolvable`, `waveCount`, `initialFreeCount`, and `sampleSolutionOrder`.
   - `getBestHintArrowId(level)`: among currently free arrows, returns the one whose removal unblocks the maximum number of newly free arrows.
4. `lib/game_core/level_generator.dart`: Implements `ILevelGenerator`:
   - Generates deadlock-free boards on `ShapeMask` using acyclic placement + `KahnSolver` verification.
   - Difficulty scaling: Levels 1–5 easy (5+ openers), every 10th level is a Boss level (1–2 openers, higher wave depth). If a seed fails constraints, deterministically increment internal sub-seed up to 50 tries then relax slightly.
5. `lib/game_core/game_session_controller.dart`: Implements `IGameSessionController`:
   - Enforces the **Same-Arrow Mercy Rule**: tapping the exact same blocked arrow twice in a row returns `TapOutcome.blockedRepeatMercy` and does NOT deduct a second heart.
   - Supports Undo stack (default 3 charges), `starBreakArrow`, `restoreHearts`, and `requestBestHint`.
6. `test/game_core/game_core_test.dart`: Comprehensive unit tests proving:
   - 500 consecutive generated levels (1..500) across all masks pass `solve().isSolvable == true`.
   - Mercy rule, undo, starBreak, heart depletion, and hint selection all work as specified.

## Exit Condition
Run `dart format lib/game_core test/game_core && dart analyze lib/game_core test/game_core && dart test test/game_core`.
Fix any errors autonomously until 100% pass, then commit:
`git add lib/game_core test/game_core && git commit -m "feat(core): pure dart generator, kahn solver, 20 masks and unit tests"`
