import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/ui/zen_ui_theme.dart';

/// Clean dark Zen modal shown when the level countdown timer reaches 0.
///
/// Offers watching a Rewarded Video for extra time (default +30s) or
/// restarting the level for free with a fresh timer.
class TimeUpDialog extends StatefulWidget {
  final IAdService? adService;
  final VoidCallback onGrantExtraTime;
  final VoidCallback onRestartLevel;
  final int bonusSeconds;

  const TimeUpDialog({
    super.key,
    this.adService,
    required this.onGrantExtraTime,
    required this.onRestartLevel,
    this.bonusSeconds = 30,
  });

  static const Key extraTimeButtonKey = Key('time_up_extra_time_button');
  static const Key restartButtonKey = Key('time_up_restart_button');

  static Future<void> show(
    BuildContext context, {
    IAdService? adService,
    required VoidCallback onGrantExtraTime,
    required VoidCallback onRestartLevel,
    int bonusSeconds = 30,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0xB304070E),
      builder: (_) => TimeUpDialog(
        adService: adService,
        onGrantExtraTime: onGrantExtraTime,
        onRestartLevel: onRestartLevel,
        bonusSeconds: bonusSeconds,
      ),
    );
  }

  @override
  State<TimeUpDialog> createState() => _TimeUpDialogState();
}

class _TimeUpDialogState extends State<TimeUpDialog> {
  bool _isLoadingAd = false;
  String? _statusMessage;

  Future<void> _handleExtraTimePressed() async {
    if (_isLoadingAd) return;

    final IAdService? adService = widget.adService;
    if (adService == null) {
      widget.onGrantExtraTime();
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
        widget.onGrantExtraTime();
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
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
          decoration: BoxDecoration(
            color: const Color(0xF20D1424),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: ZenUiColors.starlightGold.withValues(alpha: 0.40),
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
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: ZenUiColors.coralSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.hourglass_empty_rounded,
                  size: 28,
                  color: ZenUiColors.coral,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Time’s Up',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ZenUiColors.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Add +${widget.bonusSeconds} seconds to finish this constellation, or restart with a fresh clock.',
                textAlign: TextAlign.center,
                style: const TextStyle(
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
                  key: TimeUpDialog.extraTimeButtonKey,
                  onPressed: _isLoadingAd ? null : _handleExtraTimePressed,
                  style: FilledButton.styleFrom(
                    backgroundColor: ZenUiColors.starlightGold,
                    foregroundColor: ZenUiColors.background,
                    disabledBackgroundColor: ZenUiColors.starlightGold
                        .withValues(alpha: 0.45),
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
                                'Watch Ad for +${widget.bonusSeconds}s',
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
                  key: TimeUpDialog.restartButtonKey,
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
      ),
    );
  }
}
