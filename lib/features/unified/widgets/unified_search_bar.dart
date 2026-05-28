import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';

/// Text input bar at the bottom of the sidebar's upper section.
///
/// Submitting text forwards it to [onCommand] (DUR AI backend).
/// Typing "show finances" / "open finances" calls [onShowFinances] directly
/// so keyboard users get the same finance-open affordance as voice users.
class UnifiedSearchBar extends StatefulWidget {
  final Future<void> Function(String text) onCommand;
  final VoidCallback onShowFinances;

  const UnifiedSearchBar({
    required this.onCommand,
    required this.onShowFinances,
    super.key,
  });

  @override
  State<UnifiedSearchBar> createState() => _UnifiedSearchBarState();
}

class _UnifiedSearchBarState extends State<UnifiedSearchBar> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  bool _isProcessing = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _isProcessing) return;

    // Let the search bar handle "show finances" typed manually.
    final t = text.toLowerCase();
    if (t.contains('show finance') || t.contains('open finance') ||
        t.contains('view finance')) {
      _ctrl.clear();
      widget.onShowFinances();
      return;
    }

    setState(() => _isProcessing = true);
    _ctrl.clear();
    _focus.unfocus();
    try {
      await widget.onCommand(text);
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _ctrl,
            focusNode: _focus,
            style: const TextStyle(
              color: AppColors.durTextPrimary,
              fontSize: 12,
            ),
            decoration: InputDecoration(
              hintText: _isProcessing ? 'Thinking…' : 'Ask DUR anything…',
              hintStyle: const TextStyle(
                color: AppColors.durTextMuted,
                fontSize: 12,
              ),
              filled: true,
              fillColor: AppColors.durSurface,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 9,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: const BorderSide(color: AppColors.durBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: const BorderSide(color: AppColors.durBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: const BorderSide(color: AppColors.durGold),
              ),
            ),
            onSubmitted: (_) => _submit(),
            enabled: !_isProcessing,
          ),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: _isProcessing ? null : _submit,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _isProcessing
                  ? AppColors.durBorder
                  : AppColors.durGold,
            ),
            child: _isProcessing
                ? const Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: AppColors.durTextMuted,
                    ),
                  )
                : const Icon(
                    Icons.arrow_forward_rounded,
                    color: AppColors.durDark,
                    size: 16,
                  ),
          ),
        ),
      ],
    );
  }
}
