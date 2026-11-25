import 'package:flutter/material.dart';

abstract final class ListenVisionColors {
  static const background = Color(0xFF0B1220);
  static const navy = Color(0xFF14213D);
  static const surface = Color(0xFF1B2A41);
  static const amber = Color(0xFFFCA311);
  static const text = Color(0xFFF8FAFC);
  static const secondaryText = Color(0xFFCBD5E1);
  static const far = Color(0xFF2EAD6B);
  static const nearby = Color(0xFFF4B400);
  static const veryClose = Color(0xFFE63946);
  static const unknown = Color(0xFF94A3B8);
  static const outline = Color(0xFF8294AF);
}

abstract final class Space {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class ListenVisionTheme {
  static const radius = BorderRadius.all(Radius.circular(Space.lg));
  static const shape = RoundedRectangleBorder(borderRadius: radius);

  static ThemeData build() {
    const colors = ColorScheme.dark(
      primary: ListenVisionColors.amber,
      onPrimary: ListenVisionColors.background,
      secondary: ListenVisionColors.secondaryText,
      onSecondary: ListenVisionColors.background,
      surface: ListenVisionColors.background,
      surfaceContainer: ListenVisionColors.navy,
      surfaceContainerHigh: ListenVisionColors.surface,
      onSurface: ListenVisionColors.text,
      onSurfaceVariant: ListenVisionColors.secondaryText,
      outline: ListenVisionColors.outline,
      error: ListenVisionColors.veryClose,
      onError: ListenVisionColors.background,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    const controlPadding = EdgeInsets.symmetric(
      horizontal: Space.lg,
      vertical: Space.md,
    );
    return base.copyWith(
      scaffoldBackgroundColor: ListenVisionColors.background,
      textTheme: base.textTheme.copyWith(
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontSize: 32,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 18),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 16),
        labelLarge: base.textTheme.labelLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: ListenVisionColors.navy,
        foregroundColor: ListenVisionColors.text,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: const CardThemeData(
        color: ListenVisionColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: shape,
        clipBehavior: Clip.antiAlias,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              minimumSize: const Size(64, 64),
              padding: controlPadding,
              shape: shape,
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? const BorderSide(
                        color: ListenVisionColors.background,
                        width: 3,
                      )
                    : BorderSide.none,
              ),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              foregroundColor: ListenVisionColors.text,
              minimumSize: const Size(48, 56),
              padding: controlPadding,
              shape: shape,
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? const BorderSide(
                        color: ListenVisionColors.amber,
                        width: 2,
                      )
                    : const BorderSide(color: ListenVisionColors.outline),
              ),
            ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: ListenVisionColors.secondaryText,
        minTileHeight: 64,
        contentPadding: EdgeInsets.symmetric(horizontal: Space.lg),
      ),
      dividerTheme: const DividerThemeData(color: Color(0xFF405574)),
      sliderTheme: const SliderThemeData(
        inactiveTrackColor: ListenVisionColors.outline,
        activeTickMarkColor: ListenVisionColors.navy,
        inactiveTickMarkColor: ListenVisionColors.navy,
      ),
      focusColor: const Color(0x40FCA311),
    );
  }
}
