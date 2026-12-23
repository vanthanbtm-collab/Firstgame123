# Mission Brief — Agent 2: Flame 2D Zen Dark-Mode Canvas Engine

Read `CLAUDE.md` and `lib/contracts/game_contracts.dart` first.

## Your Exclusive Workspace
- Write ONLY inside: `lib/game_engine/` and `test/game_engine/`
- Depend ONLY on interfaces in `lib/contracts/game_contracts.dart` (create lightweight fake/mock `IGameSessionController` inside `test/game_engine/` for widget/engine tests).
- NEVER edit `pubspec.yaml`, `lib/contracts/`, or `lib/game_core/`.

## Deliverables to Build Autonomously
1. `lib/game_engine/zen_theme.dart`: OLED Dark-Mode palette (`#090D16` background, `#1E293B` subtle grid dots, `#38BDF8` sky-cyan active arrow, `#FCD34D` starlight amber hint/constellation glow, `#F87171` gentle coral blocked shake).
2. `lib/game_engine/arrow_component.dart`: Custom Flame `PositionComponent` rendering sleek rounded vector arrows (zero raster sprites needed — crisp at any DPI):
   - **Zero Accidental Tap UX**: On tap-down, highlight arrow + draw subtle dashed directional laser preview. Execute `controller.tapArrow(id)` ONLY on tap-up if pointer stayed within forgiveness radius.
   - Smooth 220ms cubic-out slide-off animation when `TapOutcome.escaped`.
   - Simultaneous safe release: once an arrow starts its exit animation, it is immediately non-blocking visually.
   - Gentle 180ms horizontal shake + coral pulse on `blockedFirstTime` / `blockedRepeatMercy`.
3. `lib/game_engine/constellation_glow_layer.dart`: When `levelCompleted == true`, animate glowing golden lines connecting `mask.starNodes` with twinkling star particles.
4. `lib/game_engine/starpath_game.dart`: Main `FlameGame` with smooth pinch-to-zoom and drag-to-pan (`ScaleDetector`), NO forced auto-zoom on level start, and callbacks `onLevelComplete`, `onHeartsChanged`, `onArrowEscaped(int comboCount)` for UI & audio hooks.
5. `test/game_engine/starpath_game_test.dart`: Smoke/unit tests verifying board builds cleanly from a sample `LevelData` and handles tap callbacks without throwing.

## Exit Condition
Run `dart format lib/game_engine test/game_engine && dart analyze lib/game_engine test/game_engine && flutter test test/game_engine`.
Commit when 100% green:
`git add lib/game_engine test/game_engine && git commit -m "feat(engine): flame zen dark-mode board, tap preview and constellation glow"`
