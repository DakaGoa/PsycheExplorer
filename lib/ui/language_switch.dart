import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import 'theme.dart';

/// Segmented EN / SR / СР control; collapses to a menu on narrow screens.
class LanguageSwitch extends StatelessWidget {
  const LanguageSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.compact = false,
  });

  final AppLang value;
  final ValueChanged<AppLang> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return PopupMenuButton<AppLang>(
        tooltip: 'Language',
        initialValue: value,
        onSelected: onChanged,
        color: Tokens.surfaceHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tokens.rMd),
          side: const BorderSide(color: Tokens.border),
        ),
        itemBuilder: (_) => [
          for (final l in AppLang.values) PopupMenuItem(value: l, child: Text(l.label)),
        ],
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Tokens.rSm + 2),
            border: Border.all(color: Tokens.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(value.short,
                style: const TextStyle(
                    fontFamily: Tokens.mono, fontSize: 12, fontWeight: FontWeight.w500, color: Tokens.text)),
            const Icon(Icons.expand_more_rounded, size: 16, color: Tokens.textMuted),
          ]),
        ),
      );
    }

    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Tokens.bgRaised,
        borderRadius: BorderRadius.circular(Tokens.rSm + 2),
        border: Border.all(color: Tokens.border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final l in AppLang.values)
          Tooltip(
            message: l.label,
            child: GestureDetector(
              onTap: () => onChanged(l),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: l == value ? Tokens.surfaceHigh : Colors.transparent,
                    borderRadius: BorderRadius.circular(Tokens.rSm - 1),
                    border: Border.all(color: l == value ? Tokens.borderStrong : Colors.transparent),
                  ),
                  child: Text(
                    l.short,
                    style: TextStyle(
                      fontFamily: Tokens.mono,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: l == value ? Tokens.text : Tokens.textFaint,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
