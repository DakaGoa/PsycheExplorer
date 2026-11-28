import 'package:material_ui/material_ui.dart';

/// Design tokens. One accent (teal) for actions and evidence, one quiet
/// secondary (violet) for the AI's presence; everything else is neutral.
abstract final class Tokens {
  // Neutrals
  static const bg = Color(0xFF090B11);
  static const bgRaised = Color(0xFF0E1118);
  static const surface = Color(0xFF131722);
  static const surfaceHigh = Color(0xFF1A1F2C);
  static const border = Color(0xFF242A39);
  static const borderStrong = Color(0xFF323A4D);

  static const text = Color(0xFFE8EBF2);
  static const textMuted = Color(0xFF9AA3B5);
  static const textFaint = Color(0xFF636C80);

  // Brand
  static const accent = Color(0xFF3FD8C4);
  static const accentDim = Color(0x1F3FD8C4);
  static const violet = Color(0xFF9B8CFF);
  static const violetDim = Color(0x1F9B8CFF);
  static const danger = Color(0xFFFF7A8A);
  static const dangerDim = Color(0x1FFF7A8A);

  // Radii & spacing
  static const rSm = 8.0;
  static const rMd = 12.0;
  static const rLg = 18.0;
  static const rXl = 24.0;

  static const mono = 'JetBrainsMono';
  static const sans = 'Inter';
}

ThemeData buildTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Tokens.accent,
    onPrimary: Color(0xFF04201C),
    secondary: Tokens.violet,
    onSecondary: Color(0xFF140E33),
    error: Tokens.danger,
    onError: Color(0xFF2A0710),
    surface: Tokens.surface,
    onSurface: Tokens.text,
    surfaceContainerHighest: Tokens.surfaceHigh,
    outline: Tokens.border,
    outlineVariant: Tokens.border,
  );

  const base = TextStyle(fontFamily: Tokens.sans, color: Tokens.text, letterSpacing: -0.1);
  final text = TextTheme(
    displaySmall: base.copyWith(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -1.0, height: 1.1),
    headlineSmall: base.copyWith(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.5),
    titleMedium: base.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
    titleSmall: base.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
    bodyLarge: base.copyWith(fontSize: 15.5, height: 1.6),
    bodyMedium: base.copyWith(fontSize: 14, height: 1.5),
    bodySmall: base.copyWith(fontSize: 12.5, color: Tokens.textMuted, height: 1.45),
    labelLarge: base.copyWith(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0),
    labelMedium: base.copyWith(fontSize: 12, fontWeight: FontWeight.w500, color: Tokens.textMuted),
    labelSmall: const TextStyle(
        fontFamily: Tokens.mono, fontSize: 10.5, letterSpacing: 0.6, color: Tokens.textFaint, fontWeight: FontWeight.w500),
  );

  OutlineInputBorder field(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(Tokens.rMd),
        borderSide: BorderSide(color: c),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: Tokens.sans,
    textTheme: text,
    scaffoldBackgroundColor: Tokens.bg,
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: const DividerThemeData(color: Tokens.border, thickness: 1, space: 1),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: Tokens.surfaceHigh,
        borderRadius: BorderRadius.circular(Tokens.rSm),
        border: Border.all(color: Tokens.borderStrong),
      ),
      textStyle: base.copyWith(fontSize: 12),
      waitDuration: const Duration(milliseconds: 400),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Tokens.bgRaised,
      labelStyle: const TextStyle(color: Tokens.textMuted),
      hintStyle: const TextStyle(color: Tokens.textFaint),
      helperStyle: const TextStyle(color: Tokens.textFaint, fontSize: 12),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: field(Tokens.border),
      enabledBorder: field(Tokens.border),
      focusedBorder: field(Tokens.accent),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rMd)),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Tokens.textMuted,
        minimumSize: const Size(0, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rMd)),
        textStyle: text.labelLarge,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: Tokens.textMuted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rMd)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? const Color(0xFF04201C) : Tokens.textMuted),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Tokens.accent : Tokens.surfaceHigh),
      trackOutlineColor: const WidgetStatePropertyAll(Tokens.border),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Tokens.bgRaised,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Tokens.borderStrong,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Tokens.bgRaised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tokens.rXl),
        side: const BorderSide(color: Tokens.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Tokens.surfaceHigh,
      contentTextStyle: base.copyWith(fontSize: 13.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rMd)),
    ),
    scrollbarTheme: const ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(Tokens.borderStrong),
      thickness: WidgetStatePropertyAll(4),
    ),
  );
}

/// Small uppercase monospace label, used for section eyebrows and metadata.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      );
}
