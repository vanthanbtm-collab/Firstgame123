# Mission Brief — Agent 3: Zen HUD Overlay, Star Atlas & Daily Streak UI

Read `CLAUDE.md` and `lib/contracts/game_contracts.dart` first.

## Your Exclusive Workspace
- Write ONLY inside: `lib/ui/` and `test/ui/`
- Depend ONLY on interfaces in `lib/contracts/game_contracts.dart` (do NOT import `lib/services/` or `lib/game_engine/` concrete classes; accept callbacks or interfaces via constructor).
- NEVER edit `pubspec.yaml`, `lib/contracts/`, or `lib/main.dart`.

## Deliverables to Build Autonomously
1. `lib/ui/hud_overlay.dart`: Minimalist floating Zen HUD (NO bottom banner space — full-screen clean play):
   - Top bar: Level badge + Mask title, 3 subtle heart icons, Settings gear, Star Atlas button.
   - Bottom action bar: 3 clean pill buttons — **Undo** (shows free charges, then RV icon), **Smart Hint** (RV icon), **Star Break** (RV icon + mode toggle).
2. `lib/ui/level_complete_sheet.dart`: Calm dark translucent sheet showing unlocked Constellation name, `funFact`, star completion glow, "Next Constellation" button, and subtle "Remove Ads ($3.99)" pill if `!isZenPassActive`.
3. `lib/ui/out_of_hearts_dialog.dart`: Clean modal offering **Watch Ad to Restore 3 Hearts (RV)** or **Restart Level (Free)**.
4. `lib/ui/star_atlas_screen.dart`: Grid gallery of all unlocked vs locked constellations/landmarks with completion progress counter (e.g., `4 / 20 Discovered`).
5. `lib/ui/daily_constellation_screen.dart`: Monthly calendar view showing current Daily Streak, today's puzzle button, and past missed days unlockable via `RewardPlacement.dailyArchive`.
6. `lib/ui/settings_sheet.dart`: Sound toggle, Haptics toggle, **Zen Pass — Remove Ads ($3.99)** button, mandatory Apple **Restore Purchases** button, and Privacy Policy link placeholder.
7. `test/ui/ui_widgets_test.dart`: Flutter widget tests with mocked interfaces verifying HUD buttons, Out-of-Hearts modal, and Restore Purchases button render and fire callbacks cleanly.

## Exit Condition
Run `dart format lib/ui test/ui && dart analyze lib/ui test/ui && flutter test test/ui`.
Commit when 100% green:
`git add lib/ui test/ui && git commit -m "feat(ui): zen hud, star atlas gallery, daily streak and settings"`
