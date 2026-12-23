import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/ui/zen_ui_theme.dart';

/// Clean dark Zen modal shown when the player runs out of hearts.
///
/// Offers either watching a Rewarded Video to restore 3 hearts or restarting
/// the current level for free.
class OutOfHeartsDialog extends StatefulWidget {
  final IAdService? adService;
  final VoidCallback onRestoreHearts;
  final VoidCallback onRestartLevel;
  final int maxHearts;

  const OutOfHeartsDialog({
    super.key,
    this.adService,
    required this.onRestoreHearts,
    required this.onRestartLevel,
    this.maxHearts = 3,
  });

  static const Key restoreButtonKey = Key('out_of_hearts_restore_button');
  static const Key restartButtonKey = Key('out_of_hearts_restart_button');

  static Future<void> show(
    BuildContext context, {
    IAdService? adService,
    required VoidCallback onRestoreHearts,
    required VoidCallback onRestartLevel,
    int maxHearts = 3,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0xB304070E),
      builder: (_) => OutOfHeartsDialog(
        adService: adService,
        onRestoreHearts: onRestoreHearts,
        onRestartLevel: onRestartLevel,
        maxHearts: maxHearts,
      ),
    );
  }

  @override
  State<OutOfHeartsDialog> createState() => _OutOfHeartsDialogState();
}

class _OutOfHeartsDialogState extends State<OutOfHeartsDialog> {
  bool _isLoadingAd = false;
  String? _statusMessage;

  Future<void> _handleRestorePressed() async {
    if (_isLoadingAd) return;

    final IAdService? adService = widget.adService;
    if (adService == null) {
      widget.onRestoreHearts();
      return;
    }

    setState(() {
      _isLoadingAd = true;
      _statusMessage = null;
    });

    try {
      final bool rewarded = await adService.showRewardedAd(
        RewardPlacement.restoreHearts,
      );
      if (!mounted) return;
      if (rewarded) {
        setState(() => _isLoadingAd = false);
        widget.onRestoreHearts();
      } else {
        setState(() {
          _isLoadingAd = false;
          _statusMessage = 'Ad was not completed. Try again or restart free.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingAd = false;
        _statusMessage = 'Ad unavailable right now. You can restart for free.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final int heartsCount = widget.maxHearts < 1 ? 3 : widget.maxHearts;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
        decoration: BoxDecoration(
          color: const Color(0xF20D1424),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: ZenUiColors.coral.withValues(alpha: 0.35),
            width: 1.1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x99000000),
              blurRadius: 28,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: ZenUiColors.coralSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(heartsCount, (int index) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      Icons.favorite_border_rounded,
                      size: 22,
                      color: ZenUiColors.coral.withValues(alpha: 0.85),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Out of Hearts',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ZenUiColors.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Restore your hearts to keep your current constellation progress, or start fresh for free.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ZenUiColors.textSecondary,
                fontSize: 13,
                height: 1.45,
              ),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _statusMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: ZenUiColors.coral,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: OutOfHeartsDialog.restoreButtonKey,
                onPressed: _isLoadingAd ? null : _handleRestorePressed,
                style: FilledButton.styleFrom(
                  backgroundColor: ZenUiColors.starlightGold,
                  foregroundColor: ZenUiColors.background,
                  disabledBackgroundColor: ZenUiColors.starlightGold.withValues(
                    alpha: 0.45,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 15,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isLoadingAd
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: ZenUiColors.background,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.play_circle_filled_rounded,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Watch Ad to Restore $heartsCount Hearts',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: OutOfHeartsDialog.restartButtonKey,
                onPressed: _isLoadingAd ? null : widget.onRestartLevel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: ZenUiColors.textPrimary,
                  side: const BorderSide(color: ZenUiColors.borderSubtle),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'Restart Level (Free)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
