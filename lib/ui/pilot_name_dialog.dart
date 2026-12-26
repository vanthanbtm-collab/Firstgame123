import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/ui/zen_ui_theme.dart';

/// Dark OLED onboarding / rename dialog where players choose their pilot name
/// in CosmoDrift: Arrow Rush.
class PilotNameDialog extends StatefulWidget {
  final String? initialName;
  final bool isFirstTime;

  const PilotNameDialog({super.key, this.initialName, this.isFirstTime = true});

  static const Key nameFieldKey = Key('pilot_name_text_field');
  static const Key confirmButtonKey = Key('pilot_name_confirm_button');
  static const Key skipButtonKey = Key('pilot_name_skip_button');

  static const List<String> suggestedCallsigns = <String>[
    'Nova',
    'Orion',
    'Vega',
    'Lyra',
    'Comet',
  ];

  static const String defaultFallbackName = 'StarPilot';

  /// Shows the dialog and returns the chosen trimmed name, or `null` if
  /// cancelled in edit mode.
  static Future<String?> show(
    BuildContext context, {
    String? initialName,
    bool isFirstTime = true,
  }) {
    return showDialog<String>(
      context: context,
      barrierDismissible: !isFirstTime,
      barrierColor: const Color(0xCC04070E),
      builder: (_) =>
          PilotNameDialog(initialName: initialName, isFirstTime: isFirstTime),
    );
  }

  @override
  State<PilotNameDialog> createState() => _PilotNameDialogState();
}

class _PilotNameDialogState extends State<PilotNameDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      if (widget.isFirstTime) {
        Navigator.of(context).pop(PilotNameDialog.defaultFallbackName);
        return;
      }
      setState(() => _errorText = 'Please enter a pilot name.');
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  void _selectSuggestion(String callsign) {
    _controller.text = callsign;
    _controller.selection = TextSelection.collapsed(offset: callsign.length);
    setState(() => _errorText = null);
  }

  @override
  Widget build(BuildContext context) {
    final bool firstTime = widget.isFirstTime;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          decoration: BoxDecoration(
            color: const Color(0xF50D1424),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: ZenUiColors.skyCyan.withValues(alpha: 0.36),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: ZenUiColors.skyCyan.withValues(alpha: 0.14),
                blurRadius: 30,
                spreadRadius: 1,
              ),
              const BoxShadow(
                color: Color(0x99000000),
                blurRadius: 24,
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
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: ZenUiColors.skyCyanSoft,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: ZenUiColors.skyCyan.withValues(alpha: 0.45),
                      ),
                    ),
                    child: const Icon(
                      Icons.rocket_launch_rounded,
                      size: 28,
                      color: ZenUiColors.skyCyan,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  firstTime ? 'Welcome to CosmoDrift' : 'Change Pilot Name',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: ZenUiColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  firstTime
                      ? 'Choose your pilot callsign to record your Star Atlas discoveries.'
                      : 'Update how your callsign appears across your Star Atlas.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: ZenUiColors.textSecondary,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  key: PilotNameDialog.nameFieldKey,
                  controller: _controller,
                  maxLength: 18,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  onChanged: (_) {
                    if (_errorText != null) {
                      setState(() => _errorText = null);
                    }
                  },
                  style: const TextStyle(
                    color: ZenUiColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Enter your name (e.g. Nova)',
                    hintStyle: const TextStyle(
                      color: ZenUiColors.textMuted,
                      fontSize: 14,
                    ),
                    counterStyle: const TextStyle(
                      color: ZenUiColors.textMuted,
                      fontSize: 11,
                    ),
                    errorText: _errorText,
                    prefixIcon: const Icon(
                      Icons.person_outline_rounded,
                      color: ZenUiColors.skyCyan,
                      size: 20,
                    ),
                    filled: true,
                    fillColor: ZenUiColors.surfaceElevated,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: ZenUiColors.borderSubtle,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: ZenUiColors.borderSubtle,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: ZenUiColors.skyCyan,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: PilotNameDialog.suggestedCallsigns.map((
                    String callsign,
                  ) {
                    return ActionChip(
                      key: Key('pilot_suggestion_$callsign'),
                      label: Text(callsign),
                      labelStyle: const TextStyle(
                        color: ZenUiColors.starlightGold,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      backgroundColor: ZenUiColors.starlightGoldSoft,
                      side: BorderSide(
                        color: ZenUiColors.starlightGold.withValues(
                          alpha: 0.35,
                        ),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      onPressed: () => _selectSuggestion(callsign),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: PilotNameDialog.confirmButtonKey,
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: ZenUiColors.skyCyan,
                    foregroundColor: ZenUiColors.background,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: Icon(
                    firstTime
                        ? Icons.arrow_forward_rounded
                        : Icons.check_rounded,
                    size: 20,
                  ),
                  label: Text(
                    firstTime ? 'Start Drifting' : 'Save Callsign',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  key: PilotNameDialog.skipButtonKey,
                  onPressed: () {
                    Navigator.of(context).pop(
                      firstTime ? PilotNameDialog.defaultFallbackName : null,
                    );
                  },
                  child: Text(
                    firstTime
                        ? 'Continue as ${PilotNameDialog.defaultFallbackName}'
                        : 'Cancel',
                    style: const TextStyle(
                      color: ZenUiColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
