// Bug Syndicate "check window" design, as on the web: paper background, check-paper green bands with
// security linework, ink-edged white panels with a short straight shadow, ink pill buttons, sticker badges.
import 'package:flutter/material.dart';

const kFont = 'PlusJakartaSans';

@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.paper,
    required this.surface,
    required this.surface2,
    required this.ink,
    required this.edge,
    required this.border,
    required this.text,
    required this.text2,
    required this.band,
    required this.bandLabel,
    required this.primary,
    required this.onPrimary,
    required this.link,
    required this.credit,
    required this.success,
    required this.successBg,
    required this.error,
    required this.errorBg,
    required this.warning,
    required this.warningBg,
    required this.info,
    required this.infoBg,
    required this.pending,
    required this.pendingBg,
    required this.mint,
    required this.coral,
    required this.sun,
    required this.sky,
    required this.gold,
    required this.goldDeep,
    required this.goldRim,
    required this.navy,
    required this.disabled,
    required this.danger,
    required this.dark,
  });

  final Color paper, surface, surface2, ink, edge, border, text, text2, band, bandLabel, primary, onPrimary, link, credit;
  final Color success, successBg, error, errorBg, warning, warningBg, info, infoBg, pending, pendingBg;
  final Color mint, coral, sun, sky, gold, goldDeep, goldRim, navy, disabled, danger;
  final bool dark;

  static const light = Palette(
    paper: Color(0xFFFBFAF6),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF1F4F2),
    ink: Color(0xFF0E1B33),
    edge: Color(0xD90E1B33),
    border: Color(0xFFE4DED3),
    text: Color(0xFF0E1B33),
    text2: Color(0xFF56637A),
    band: Color(0xFFE3EEE6),
    bandLabel: Color(0xFF2F6B4F),
    primary: Color(0xFF0E1B33),
    onPrimary: Color(0xFFFFFFFF),
    link: Color(0xFF1D4ED8),
    credit: Color(0xFF075E38),
    success: Color(0xFF16A34A),
    successBg: Color(0xFFF0FDF4),
    error: Color(0xFFB91C1C),
    errorBg: Color(0xFFFEF2F2),
    warning: Color(0xFFB45309),
    warningBg: Color(0xFFFFFBEB),
    info: Color(0xFF1D4ED8),
    infoBg: Color(0xFFEFF6FF),
    pending: Color(0xFFC2410C),
    pendingBg: Color(0xFFFFF7ED),
    mint: Color(0xFF4FDCA3),
    coral: Color(0xFFFF6A4F),
    sun: Color(0xFFFAE146),
    sky: Color(0xFFCFE0FF),
    gold: Color(0xFFD9AE3A),
    goldDeep: Color(0xFFB8860B),
    goldRim: Color(0xFF8A6508),
    navy: Color(0xFF14213D),
    disabled: Color(0xFF94A3B8),
    danger: Color(0xFFDC2626),
    dark: false,
  );

  static const night = Palette(
    paper: Color(0xFF0C1424),
    surface: Color(0xFF111A2E),
    surface2: Color(0xFF1A2540),
    ink: Color(0xFFE7ECF5),
    edge: Color(0x59E7ECF5),
    border: Color(0xFF263352),
    text: Color(0xFFE2E8F0),
    text2: Color(0xFF94A3B8),
    band: Color(0xFF12291F),
    bandLabel: Color(0xFF7FE0A8),
    primary: Color(0xFFF5D43A),
    onPrimary: Color(0xFF0E1B33),
    link: Color(0xFF7AA7FF),
    credit: Color(0xFF7FE0A8),
    success: Color(0xFF22C55E),
    successBg: Color(0xFF052E16),
    error: Color(0xFFF87171),
    errorBg: Color(0xFF450A0A),
    warning: Color(0xFFFBBF24),
    warningBg: Color(0xFF451A03),
    info: Color(0xFF93C5FD),
    infoBg: Color(0xFF172554),
    pending: Color(0xFFFB923C),
    pendingBg: Color(0xFF431407),
    mint: Color(0xFF4FDCA3),
    coral: Color(0xFFFF6A4F),
    sun: Color(0xFFF5D43A),
    sky: Color(0xFFCFE0FF),
    gold: Color(0xFFD9AE3A),
    goldDeep: Color(0xFFB8860B),
    goldRim: Color(0xFF8A6508),
    navy: Color(0xFF070D1A),
    disabled: Color(0xFF5B6B8C),
    danger: Color(0xFFDC2626),
    dark: true,
  );

  /// The short straight drop under primary panels.
  Color get hardShadow => dark ? Colors.black : ink;

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) => t < 0.5 ? this : (other as Palette? ?? this);
}

extension PaletteX on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>() ?? Palette.light;
}

TextStyle ts(double size, FontWeight w, Color c, {double? height, double? spacing, TextDecoration? deco, List<FontFeature>? features}) =>
    TextStyle(fontFamily: kFont, fontSize: size, fontWeight: w, color: c, height: height, letterSpacing: spacing, decoration: deco, fontFeatures: features);

const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme(Palette p) {
  final scheme = ColorScheme(
    brightness: p.dark ? Brightness.dark : Brightness.light,
    primary: p.primary,
    onPrimary: p.onPrimary,
    secondary: p.link,
    onSecondary: Colors.white,
    error: p.error,
    onError: Colors.white,
    surface: p.surface,
    onSurface: p.text,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: kFont, scaffoldBackgroundColor: p.paper);
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: c, width: w));
  return base.copyWith(
    extensions: [p],
    textTheme: base.textTheme.apply(fontFamily: kFont, bodyColor: p.text, displayColor: p.text),
    appBarTheme: AppBarTheme(
      backgroundColor: p.surface,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: ts(17, FontWeight.w700, p.ink),
      shape: Border(bottom: BorderSide(color: p.edge, width: 1)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: border(p.edge),
      enabledBorder: border(p.edge),
      focusedBorder: border(p.link, 2),
      errorBorder: border(p.error, 1.5),
      focusedErrorBorder: border(p.error, 2),
      disabledBorder: border(p.border),
      labelStyle: ts(15, FontWeight.w500, p.text2),
      floatingLabelStyle: ts(15, FontWeight.w600, p.text),
      hintStyle: ts(15, FontWeight.w500, p.disabled),
      helperStyle: ts(13, FontWeight.w500, p.text2, height: 1.35),
      errorStyle: ts(13, FontWeight.w600, p.error, height: 1.35),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.sun,
      height: 66,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => ts(11.5, s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w600, p.ink)),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? const Color(0xFF0E1B33) : p.ink, size: 22)),
    ),
    snackBarTheme: SnackBarThemeData(backgroundColor: p.ink, contentTextStyle: ts(14, FontWeight.w600, p.dark ? p.paper : Colors.white)),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.primary),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onPrimary : p.surface),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.primary : p.disabled),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.primary : Colors.transparent),
      checkColor: WidgetStateProperty.all(p.onPrimary),
      side: BorderSide(color: p.ink, width: 1.5),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.primary : p.ink)),
    sliderTheme: SliderThemeData(activeTrackColor: p.primary, thumbColor: p.primary, inactiveTrackColor: p.border, overlayColor: p.primary.withValues(alpha: 0.12)),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.surface, surfaceTintColor: Colors.transparent, showDragHandle: true, dragHandleColor: p.disabled),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: p.edge)),
      titleTextStyle: ts(19, FontWeight.w800, p.text),
      contentTextStyle: ts(15, FontWeight.w500, p.text, height: 1.45),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: p.ink,
      unselectedLabelColor: p.text2,
      labelStyle: ts(14, FontWeight.w700, p.ink),
      unselectedLabelStyle: ts(14, FontWeight.w600, p.text2),
      indicatorColor: p.ink,
      dividerColor: p.border,
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: p.link, selectionColor: p.link.withValues(alpha: 0.25), selectionHandleColor: p.link),
  );
}
