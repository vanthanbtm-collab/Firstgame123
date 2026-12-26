import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/ui/zen_ui_theme.dart';

/// Calm dark translucent completion sheet displayed when a constellation level
/// is cleared.
class LevelCompleteSheet extends StatelessWidget {
  final ShapeMask mask;
  final int levelNumber;
  final int heartsRemaining;
  final int maxHearts;
  final int? clearDurationSeconds;
  final int? remainingSeconds;
  final String? playerName;
  final bool isZenPassActive;
  final VoidCallback onNextLevel;
  final VoidCallback? onRemoveAds;
  final IPurchaseService? purchaseService;

  const LevelCompleteSheet({
    super.key,
    required this.mask,
    required this.levelNumber,
    this.heartsRemaining = 3,
    this.maxHearts = 3,
    this.clearDurationSeconds,
    this.remainingSeconds,
    this.playerName,
    required this.isZenPassActive,
    required this.onNextLevel,
    this.onRemoveAds,
    this.purchaseService,
  });

  static const Key nextButtonKey = Key('level_complete_next_button');
  static const Key removeAdsPillKey = Key('level_complete_remove_ads_pill');

  static Future<void> show(
    BuildContext context, {
    required ShapeMask mask,
    required int levelNumber,
    int heartsRemaining = 3,
    int maxHearts = 3,
    int? clearDurationSeconds,
    int? remainingSeconds,
    String? playerName,
    required bool isZenPassActive,
    required VoidCallback onNextLevel,
    VoidCallback? onRemoveAds,
    IPurchaseService? purchaseService,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LevelCompleteSheet(
        mask: mask,
        levelNumber: levelNumber,
        heartsRemaining: heartsRemaining,
        maxHearts: maxHearts,
        clearDurationSeconds: clearDurationSeconds,
        remainingSeconds: remainingSeconds,
        playerName: playerName,
        isZenPassActive: isZenPassActive,
        onNextLevel: onNextLevel,
        onRemoveAds: onRemoveAds,
        purchaseService: purchaseService,
      ),
    );
  }

  static String _formatTime(int seconds) {
    final int clamped = seconds < 0 ? 0 : seconds;
    final int mins = clamped ~/ 60;
    final int secs = clamped % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  void _handleRemoveAds() {
    if (onRemoveAds != null) {
      onRemoveAds!();
      return;
    }
    purchaseService?.purchaseZenPass();
  }

  @override
  Widget build(BuildContext context) {
    final bool zenActive =
        isZenPassActive || (purchaseService?.isZenPassActive ?? false);
    final int clampedMax = maxHearts < 1 ? 3 : maxHearts;
    final int clampedHearts = heartsRemaining.clamp(0, clampedMax);

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        decoration: BoxDecoration(
          color: const Color(0xEB0C1322),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: ZenUiColors.starlightGold.withValues(alpha: 0.32),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: ZenUiColors.starlightGold.withValues(alpha: 0.14),
              blurRadius: 36,
              spreadRadius: 2,
            ),
            const BoxShadow(
              color: Color(0x99000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: ZenUiColors.starlightGoldSoft,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: ZenUiColors.starlightGold.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  'LEVEL $levelNumber CLEARED • ${formatMaskCategory(mask.category).toUpperCase()}',
                  style: const TextStyle(
                    color: ZenUiColors.starlightGold,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 132,
                    height: 132,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          ZenUiColors.starlightGold.withValues(alpha: 0.28),
                          ZenUiColors.skyCyan.withValues(alpha: 0.08),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                  ConstellationPreview(
                    mask: mask,
                    isUnlocked: true,
                    size: 112,
                    showGlow: true,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(clampedMax, (int index) {
                  final bool earned = index < clampedHearts;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      earned ? Icons.star_rounded : Icons.star_outline_rounded,
                      size: 22,
                      color: earned
                          ? ZenUiColors.starlightGold
                          : ZenUiColors.textMuted.withValues(alpha: 0.5),
                    ),
                  );
                }),
              ),
              if (playerName != null && playerName!.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Stellar drift, ${playerName!.trim()}!',
                  style: const TextStyle(
                    color: ZenUiColors.starlightGold,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (clearDurationSeconds != null) ...[
                const SizedBox(height: 6),
                Text(
                  remainingSeconds != null
                      ? 'Cleared in ${_formatTime(clearDurationSeconds!)} • ${_formatTime(remainingSeconds!)} left'
                      : 'Cleared in ${_formatTime(clearDurationSeconds!)}',
                  style: const TextStyle(
                    color: ZenUiColors.skyCyan,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                mask.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: ZenUiColors.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: ZenUiColors.surfaceElevated.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: ZenUiColors.borderSubtle),
                ),
                child: Text(
                  mask.funFact,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: ZenUiColors.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: nextButtonKey,
                  onPressed: onNextLevel,
                  style: FilledButton.styleFrom(
                    backgroundColor: ZenUiColors.skyCyan,
                    foregroundColor: ZenUiColors.background,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                  label: const Text(
                    'Next Constellation',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
              if (!zenActive) ...[
                const SizedBox(height: 12),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: removeAdsPillKey,
                    onTap: _handleRemoveAds,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: ZenUiColors.starlightGoldSoft,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: ZenUiColors.starlightGold.withValues(
                            alpha: 0.38,
                          ),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.spa_rounded,
                            size: 15,
                            color: ZenUiColors.starlightGold,
                          ),
                          SizedBox(width: 7),
                          Text(
                            'Remove Ads (\$3.99)',
                            style: TextStyle(
                              color: ZenUiColors.starlightGold,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
