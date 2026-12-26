import 'package:material_ui/material_ui.dart';

/// Colours beyond Material's scheme. Read with `context.colors`.
class IronColors extends ThemeExtension<IronColors> {
  const IronColors({
    required this.background,
    required this.surface,
    required this.raised,
    required this.border,
    required this.text,
    required this.muted,
    required this.faint,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.warning,
    required this.danger,
    required this.track,
  });

  final Color background;
  final Color surface;

  /// Inputs, selected rows and other surfaces that sit on a card.
  final Color raised;
  final Color border;
  final Color text;
  final Color muted;
  final Color faint;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color warning;
  final Color danger;

  /// Unfilled part of bars and scales.
  final Color track;

  static const dark = IronColors(
    background: Color(0xFF0B0C0C),
    surface: Color(0xFF141616),
    raised: Color(0xFF1C1F1F),
    border: Color(0xFF272B2A),
    text: Color(0xFFECEEEC),
    muted: Color(0xFFA0A6A2),
    faint: Color(0xFF858C88),
    accent: Color(0xFFB4DC4E),
    onAccent: Color(0xFF10140A),
    accentSoft: Color(0xFF242C14),
    warning: Color(0xFFE3A74A),
    danger: Color(0xFFEB7560),
    track: Color(0xFF2B302E),
  );

  static const light = IronColors(
    background: Color(0xFFF4F5F3),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFECEEEA),
    border: Color(0xFFDDE0DB),
    text: Color(0xFF161816),
    muted: Color(0xFF565D58),
    faint: Color(0xFF626964),
    accent: Color(0xFF4C7410),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFE6EFD4),
    warning: Color(0xFF8F5A00),
    danger: Color(0xFFB5361F),
    track: Color(0xFFDCE0D9),
  );

  @override
  IronColors copyWith() => this;

  @override
  IronColors lerp(IronColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return IronColors(
      background: c(background, other.background),
      surface: c(surface, other.surface),
      raised: c(raised, other.raised),
      border: c(border, other.border),
      text: c(text, other.text),
      muted: c(muted, other.muted),
      faint: c(faint, other.faint),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      accentSoft: c(accentSoft, other.accentSoft),
      warning: c(warning, other.warning),
      danger: c(danger, other.danger),
      track: c(track, other.track),
    );
  }
}

extension ThemeContext on BuildContext {
  IronColors get colors => Theme.of(this).extension<IronColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);
}

abstract final class Insets {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class Radii {
  static const control = 8.0;
  static const card = 14.0;
  static const sheet = 20.0;
}

/// Archivo, using its width axis: large figures are set wide like the numbers
/// cast into weight plates, and running text stays at normal width.
TextStyle archivo(
  double size, {
  double weight = 400,
  double width = 100,
  double height = 1.4,
  double tracking = 0,
  Color? color,
  bool tabular = false,
}) => TextStyle(
  fontFamily: 'Archivo',
  fontSize: size,
  height: height,
  letterSpacing: size * tracking,
  color: color,
  fontWeight: FontWeight.values[(weight / 100).round() - 1],
  fontVariations: [FontVariation('wght', weight), FontVariation('wdth', width)],
  fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
);

TextTheme _textTheme(IronColors c) => TextTheme(
  displayLarge: archivo(
    56,
    weight: 600,
    width: 118,
    height: 1,
    tracking: -.03,
    color: c.text,
  ),
  displayMedium: archivo(
    36,
    weight: 600,
    width: 114,
    height: 1.05,
    tracking: -.025,
    color: c.text,
  ),
  displaySmall: archivo(
    24,
    weight: 600,
    width: 110,
    height: 1.1,
    tracking: -.015,
    color: c.text,
  ),
  headlineMedium: archivo(
    26,
    weight: 600,
    width: 108,
    height: 1.15,
    tracking: -.02,
    color: c.text,
  ),
  headlineSmall: archivo(
    20,
    weight: 600,
    width: 105,
    height: 1.2,
    tracking: -.012,
    color: c.text,
  ),
  titleLarge: archivo(
    18,
    weight: 600,
    height: 1.25,
    tracking: -.008,
    color: c.text,
  ),
  titleMedium: archivo(15, weight: 600, height: 1.3, color: c.text),
  titleSmall: archivo(13.5, weight: 600, height: 1.3, color: c.text),
  bodyLarge: archivo(15, height: 1.5, color: c.text),
  bodyMedium: archivo(14, height: 1.45, color: c.text),
  bodySmall: archivo(12.5, height: 1.4, tracking: .004, color: c.muted),
  labelLarge: archivo(14, weight: 600, height: 1.2, color: c.text),
  labelMedium: archivo(
    12.5,
    weight: 500,
    height: 1.2,
    tracking: .004,
    color: c.muted,
  ),
  labelSmall: archivo(
    11.5,
    weight: 500,
    height: 1.2,
    tracking: .008,
    color: c.muted,
  ),
);

/// A rounded border whose floating label sits inside the field. Material's own
/// outline puts the label across the border, which looks cut off on a filled
/// field with no visible outline.
class _FieldBorder extends OutlineInputBorder {
  const _FieldBorder({super.borderSide, super.borderRadius});

  @override
  bool get isOutline => false;

  @override
  _FieldBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => _FieldBorder(
    borderSide: borderSide ?? this.borderSide,
    borderRadius: borderRadius ?? this.borderRadius,
  );
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final c = dark ? IronColors.dark : IronColors.light;
  final text = _textTheme(c);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    primaryContainer: c.accentSoft,
    onPrimaryContainer: c.text,
    secondary: c.muted,
    onSecondary: c.background,
    secondaryContainer: c.accentSoft,
    onSecondaryContainer: c.text,
    error: c.danger,
    onError: dark ? const Color(0xFF1A0704) : Colors.white,
    surface: c.surface,
    onSurface: c.text,
    onSurfaceVariant: c.muted,
    surfaceContainerLowest: c.background,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surface,
    surfaceContainerHighest: c.raised,
    outline: c.faint,
    outlineVariant: c.border,
    surfaceTint: Colors.transparent,
  );
  final controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Radii.control),
  );
  OutlineInputBorder field(Color color, [double width = 1]) => _FieldBorder(
    borderRadius: BorderRadius.circular(Radii.control),
    borderSide: BorderSide(color: color, width: width),
  );
  const buttonPadding = EdgeInsets.symmetric(horizontal: 16, vertical: 12);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.background,
    canvasColor: c.background,
    fontFamily: 'Archivo',
    textTheme: text,
    extensions: [c],
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: c.muted, size: 20),
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
      iconTheme: IconThemeData(color: c.text, size: 22),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: buttonPadding,
        minimumSize: const Size(48, 44),
        shape: controlShape,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        side: BorderSide(color: c.border),
        padding: buttonPadding,
        minimumSize: const Size(48, 44),
        shape: controlShape,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.text,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        minimumSize: const Size(44, 40),
        shape: controlShape,
        textStyle: text.labelLarge,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.raised,
      contentPadding: const EdgeInsets.fromLTRB(14, 8, 14, 9),
      border: field(Colors.transparent),
      enabledBorder: field(Colors.transparent),
      focusedBorder: field(c.accent, 1.5),
      errorBorder: field(c.danger),
      focusedErrorBorder: field(c.danger, 1.5),
      labelStyle: text.bodyMedium!.copyWith(color: c.muted),
      floatingLabelStyle: text.bodyMedium!.copyWith(color: c.muted),
      hintStyle: text.bodyMedium!.copyWith(color: c.faint),
      helperStyle: text.bodySmall,
      errorStyle: text.bodySmall!.copyWith(color: c.danger),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.accent,
      foregroundColor: c.onAccent,
      elevation: 3,
      highlightElevation: 1,
      extendedTextStyle: text.labelLarge!.copyWith(color: c.onAccent),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surface,
      selectedColor: c.accentSoft,
      side: BorderSide(color: c.border),
      shape: controlShape,
      labelStyle: text.labelLarge!,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(controlShape),
        side: WidgetStatePropertyAll(BorderSide(color: c.border)),
        textStyle: WidgetStatePropertyAll(text.labelLarge),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? c.raised : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.text : c.muted,
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.onAccent : c.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.accent : c.raised,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.transparent : c.border,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.sheet),
        side: BorderSide(color: c.border),
      ),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium!.copyWith(color: c.muted),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: c.track,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.raised,
      surfaceTintColor: Colors.transparent,
      textStyle: text.bodyMedium,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        side: BorderSide(color: c.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? c.raised : c.text,
      contentTextStyle: text.bodyMedium!.copyWith(
        color: dark ? c.text : c.surface,
      ),
      actionTextColor: dark ? c.accent : const Color(0xFFB4DC4E),
      shape: controlShape,
      width: null,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      textStyle: text.bodySmall!.copyWith(color: c.text),
      decoration: BoxDecoration(
        color: c.raised,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.border),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: c.accentSoft,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.labelSmall!.copyWith(
          color: s.contains(WidgetState.selected) ? c.text : c.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 23,
          color: s.contains(WidgetState.selected) ? c.accent : c.muted,
        ),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accent),
  );
}
