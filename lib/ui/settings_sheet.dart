import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/ui/pilot_name_dialog.dart';
import 'package:star_arrow_escape/ui/zen_ui_theme.dart';

/// Dark translucent Zen Settings bottom sheet.
///
/// Provides Sound & Haptics toggles, Zen Pass (Remove Ads $3.99), mandatory
/// Apple Restore Purchases action, and Privacy Policy link placeholder.
class SettingsSheet extends StatefulWidget {
  final bool soundEnabled;
  final bool hapticsEnabled;
  final bool isZenPassActive;
  final String? playerName;
  final ValueChanged<String>? onPlayerNameChanged;
  final ValueChanged<bool> onSoundChanged;
  final ValueChanged<bool> onHapticsChanged;
  final IPurchaseService? purchaseService;
  final Future<bool> Function()? onPurchaseZenPass;
  final Future<bool> Function()? onRestorePurchases;
  final VoidCallback? onOpenPrivacyPolicy;
  final String privacyPolicyUrl;

  const SettingsSheet({
    super.key,
    required this.soundEnabled,
    required this.hapticsEnabled,
    this.isZenPassActive = false,
    this.playerName,
    this.onPlayerNameChanged,
    required this.onSoundChanged,
    required this.onHapticsChanged,
    this.purchaseService,
    this.onPurchaseZenPass,
    this.onRestorePurchases,
    this.onOpenPrivacyPolicy,
    this.privacyPolicyUrl = 'https://cosmodrift.example.com/privacy',
  });

  static const Key soundSwitchKey = Key('settings_sound_switch');
  static const Key hapticsSwitchKey = Key('settings_haptics_switch');
  static const Key editNameButtonKey = Key('settings_edit_name_button');
  static const Key zenPassButtonKey = Key('settings_zen_pass_button');
  static const Key restorePurchasesButtonKey = Key(
    'settings_restore_purchases_button',
  );
  static const Key privacyPolicyButtonKey = Key(
    'settings_privacy_policy_button',
  );

  static Future<void> show(
    BuildContext context, {
    required bool soundEnabled,
    required bool hapticsEnabled,
    bool isZenPassActive = false,
    String? playerName,
    ValueChanged<String>? onPlayerNameChanged,
    required ValueChanged<bool> onSoundChanged,
    required ValueChanged<bool> onHapticsChanged,
    IPurchaseService? purchaseService,
    Future<bool> Function()? onPurchaseZenPass,
    Future<bool> Function()? onRestorePurchases,
    VoidCallback? onOpenPrivacyPolicy,
    String privacyPolicyUrl = 'https://cosmodrift.example.com/privacy',
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SettingsSheet(
        soundEnabled: soundEnabled,
        hapticsEnabled: hapticsEnabled,
        isZenPassActive: isZenPassActive,
        playerName: playerName,
        onPlayerNameChanged: onPlayerNameChanged,
        onSoundChanged: onSoundChanged,
        onHapticsChanged: onHapticsChanged,
        purchaseService: purchaseService,
        onPurchaseZenPass: onPurchaseZenPass,
        onRestorePurchases: onRestorePurchases,
        onOpenPrivacyPolicy: onOpenPrivacyPolicy,
        privacyPolicyUrl: privacyPolicyUrl,
      ),
    );
  }

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late bool _soundEnabled;
  late bool _hapticsEnabled;
  late bool _isZenPassActive;
  String? _playerName;
  bool _isBusy = false;
  String? _feedbackMessage;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    _soundEnabled = widget.soundEnabled;
    _hapticsEnabled = widget.hapticsEnabled;
    _playerName = widget.playerName;
    _isZenPassActive =
        widget.isZenPassActive ||
        (widget.purchaseService?.isZenPassActive ?? false);
  }

  Future<void> _handleEditName() async {
    final String? updated = await PilotNameDialog.show(
      context,
      initialName: _playerName,
      isFirstTime: false,
    );
    if (!mounted || updated == null || updated.trim().isEmpty) return;
    final String trimmed = updated.trim();
    setState(() => _playerName = trimmed);
    widget.onPlayerNameChanged?.call(trimmed);
  }

  Future<void> _handlePurchaseZenPass() async {
    if (_isBusy || _isZenPassActive) return;

    setState(() {
      _isBusy = true;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });

    try {
      bool purchased = false;
      if (widget.onPurchaseZenPass != null) {
        purchased = await widget.onPurchaseZenPass!();
      } else if (widget.purchaseService != null) {
        purchased = await widget.purchaseService!.purchaseZenPass();
      }

      if (!mounted) return;
      setState(() {
        _isBusy = false;
        if (purchased) {
          _isZenPassActive = true;
          _feedbackMessage = 'Zen Pass activated. Enjoy ad-free stargazing.';
          _feedbackIsError = false;
        } else {
          _feedbackMessage = 'Purchase was not completed.';
          _feedbackIsError = true;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _feedbackMessage = 'Unable to connect to the store right now.';
        _feedbackIsError = true;
      });
    }
  }

  Future<void> _handleRestorePurchases() async {
    if (_isBusy) return;

    setState(() {
      _isBusy = true;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });

    try {
      bool restored = false;
      if (widget.onRestorePurchases != null) {
        restored = await widget.onRestorePurchases!();
      } else if (widget.purchaseService != null) {
        restored = await widget.purchaseService!.restorePurchases();
      }

      if (!mounted) return;
      setState(() {
        _isBusy = false;
        if (restored) {
          _isZenPassActive = true;
          _feedbackMessage = 'Purchases restored successfully.';
          _feedbackIsError = false;
        } else {
          _feedbackMessage = 'No previous Zen Pass purchase found.';
          _feedbackIsError = false;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _feedbackMessage = 'Could not restore purchases right now.';
        _feedbackIsError = true;
      });
    }
  }

  void _handlePrivacyPolicy() {
    if (widget.onOpenPrivacyPolicy != null) {
      widget.onOpenPrivacyPolicy!();
      return;
    }

    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: ZenUiColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: ZenUiColors.borderSubtle),
        ),
        title: const Text(
          'Privacy Policy',
          style: TextStyle(color: ZenUiColors.textPrimary),
        ),
        content: Text(
          'CosmoDrift: Arrow Rush Privacy Policy is hosted at:\n\n${widget.privacyPolicyUrl}',
          style: const TextStyle(color: ZenUiColors.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(
              'Close',
              style: TextStyle(color: ZenUiColors.skyCyan),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
        decoration: BoxDecoration(
          color: const Color(0xF20D1424),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: ZenUiColors.borderSubtle),
          boxShadow: const [
            BoxShadow(
              color: Color(0x99000000),
              blurRadius: 28,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ZenUiColors.textMuted.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Settings',
                      style: TextStyle(
                        color: ZenUiColors.textPrimary,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: ZenUiColors.textSecondary,
                    ),
                    tooltip: 'Close Settings',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (widget.onPlayerNameChanged != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: ZenUiColors.surfaceElevated.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: ZenUiColors.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: ZenUiColors.starlightGoldSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.person_rounded,
                          size: 19,
                          color: ZenUiColors.starlightGold,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Pilot Callsign',
                              style: TextStyle(
                                color: ZenUiColors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              (_playerName != null && _playerName!.isNotEmpty)
                                  ? _playerName!
                                  : PilotNameDialog.defaultFallbackName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: ZenUiColors.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        key: SettingsSheet.editNameButtonKey,
                        onPressed: _handleEditName,
                        icon: const Icon(
                          Icons.edit_rounded,
                          size: 15,
                          color: ZenUiColors.skyCyan,
                        ),
                        label: const Text(
                          'Edit',
                          style: TextStyle(
                            color: ZenUiColors.skyCyan,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              _SettingsToggleTile(
                icon: Icons.volume_up_rounded,
                title: 'Sound',
                subtitle: 'Ambient chime & arrow release audio',
                value: _soundEnabled,
                switchKey: SettingsSheet.soundSwitchKey,
                onChanged: (bool value) {
                  setState(() => _soundEnabled = value);
                  widget.onSoundChanged(value);
                },
              ),
              const SizedBox(height: 10),
              _SettingsToggleTile(
                icon: Icons.vibration_rounded,
                title: 'Haptics',
                subtitle: 'Subtle tactile pulse on tap & clear',
                value: _hapticsEnabled,
                switchKey: SettingsSheet.hapticsSwitchKey,
                onChanged: (bool value) {
                  setState(() => _hapticsEnabled = value);
                  widget.onHapticsChanged(value);
                },
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: SettingsSheet.zenPassButtonKey,
                  onPressed: (_isBusy || _isZenPassActive)
                      ? null
                      : _handlePurchaseZenPass,
                  style: FilledButton.styleFrom(
                    backgroundColor: _isZenPassActive
                        ? ZenUiColors.emerald.withValues(alpha: 0.2)
                        : ZenUiColors.starlightGold,
                    foregroundColor: _isZenPassActive
                        ? ZenUiColors.emerald
                        : ZenUiColors.background,
                    disabledBackgroundColor: _isZenPassActive
                        ? ZenUiColors.emerald.withValues(alpha: 0.16)
                        : ZenUiColors.starlightGold.withValues(alpha: 0.45),
                    disabledForegroundColor: _isZenPassActive
                        ? ZenUiColors.emerald
                        : ZenUiColors.background,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 15,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: Icon(
                    _isZenPassActive
                        ? Icons.verified_rounded
                        : Icons.spa_rounded,
                    size: 20,
                  ),
                  label: Text(
                    _isZenPassActive
                        ? 'Zen Pass Active — Ads Removed'
                        : 'Zen Pass — Remove Ads (\$3.99)',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: SettingsSheet.restorePurchasesButtonKey,
                  onPressed: _isBusy ? null : _handleRestorePurchases,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ZenUiColors.textPrimary,
                    side: const BorderSide(color: ZenUiColors.borderSubtle),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.restore_rounded, size: 19),
                  label: const Text(
                    'Restore Purchases',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (_feedbackMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _feedbackMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _feedbackIsError
                        ? ZenUiColors.coral
                        : ZenUiColors.emerald,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Center(
                child: TextButton.icon(
                  key: SettingsSheet.privacyPolicyButtonKey,
                  onPressed: _handlePrivacyPolicy,
                  icon: const Icon(
                    Icons.privacy_tip_outlined,
                    size: 16,
                    color: ZenUiColors.textSecondary,
                  ),
                  label: const Text(
                    'Privacy Policy',
                    style: TextStyle(
                      color: ZenUiColors.textSecondary,
                      fontSize: 13,
                      decoration: TextDecoration.underline,
                      decorationColor: ZenUiColors.textMuted,
                    ),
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

class _SettingsToggleTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final Key switchKey;
  final ValueChanged<bool> onChanged;

  const _SettingsToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.switchKey,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: ZenUiColors.surfaceElevated.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ZenUiColors.borderSubtle),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: ZenUiColors.skyCyanSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: ZenUiColors.skyCyan),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: ZenUiColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: ZenUiColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            key: switchKey,
            value: value,
            activeThumbColor: ZenUiColors.skyCyan,
            activeTrackColor: ZenUiColors.skyCyanSoft,
            inactiveThumbColor: ZenUiColors.textMuted,
            inactiveTrackColor: ZenUiColors.background,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
