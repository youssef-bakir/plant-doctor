import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ThimarTheme {
  static const String fontFamily = 'Cairo';

  static const Color emeraldDeep = Color(0xFF0A3626);
  static const Color emerald = Color(0xFF12523A);
  static const Color emeraldBright = Color(0xFF1D7A56);
  static const Color emeraldSoft = Color(0xFFE3F1EA);

  static const Color gold = Color(0xFF9C6509);
  static const Color goldLight = Color(0xFFF3C14B);
  static const Color goldSoft = Color(0xFFFDF3D8);

  static const Color info = Color(0xFF155680);
  static const Color infoSoft = Color(0xFFE3F0F8);

  static const Color danger = Color(0xFFA63426);
  static const Color dangerSoft = Color(0xFFFCEBE8);

  static const Color bgLight = Color(0xFFF2F5F3);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color borderLight = Color(0xFFD0DDD6);
  static const Color inkLight = Color(0xFF111D17);
  static const Color mutedLight = Color(0xFF43584F);

  static const Color bgDark = Color(0xFF0B120F);
  static const Color surfaceDark = Color(0xFF14201A);
  static const Color surfaceDarkElevated = Color(0xFF1B2B23);
  static const Color borderDark = Color(0xFF283D33);
  static const Color inkDark = Color(0xFFF0F5F2);
  static const Color mutedDark = Color(0xFFA6BBB0);

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: emerald,
      onPrimary: Colors.white,
      primaryContainer: emeraldSoft,
      onPrimaryContainer: emeraldDeep,
      secondary: gold,
      onSecondary: Colors.white,
      secondaryContainer: goldSoft,
      onSecondaryContainer: Color(0xFF4F3203),
      surface: cardLight,
      onSurface: inkLight,
      onSurfaceVariant: mutedLight,
      outline: borderLight,
      error: danger,
      onError: Colors.white,
    );

    final base = ThemeData.from(colorScheme: scheme, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: bgLight,
      textTheme: base.textTheme.apply(
        fontFamily: fontFamily,
        bodyColor: inkLight,
        displayColor: inkLight,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: emerald,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18.5,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
        iconTheme: IconThemeData(color: Colors.white),
      ),
      cardTheme: CardThemeData(
        color: cardLight,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderLight, width: 1),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: cardLight,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: inkLight,
        ),
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          color: inkLight,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: cardLight,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: emeraldDeep,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
        behavior: SnackBarBehavior.floating,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardLight,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: emerald, width: 1.8),
        ),
        labelStyle: const TextStyle(fontFamily: fontFamily, color: mutedLight, fontWeight: FontWeight.w600),
        hintStyle: const TextStyle(fontFamily: fontFamily, color: mutedLight),
        prefixIconColor: emerald,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: emerald,
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFB8C7BF),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: emerald,
          backgroundColor: cardLight,
          minimumSize: const Size(0, 46),
          side: const BorderSide(color: emerald, width: 1.3),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: emerald,
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.selected) ? emerald : bgLight;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.selected) ? Colors.white : inkLight;
          }),
          side: const WidgetStatePropertyAll(BorderSide(color: borderLight)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cardLight,
        selectedColor: emerald,
        disabledColor: bgLight,
        checkmarkColor: Colors.white,
        side: const BorderSide(color: borderLight),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          color: inkLight,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        textColor: inkLight,
        iconColor: emerald,
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: emerald,
        inactiveTrackColor: Color(0xFFCEE0D6),
        thumbColor: emerald,
      ),
      dividerTheme: const DividerThemeData(color: borderLight, thickness: 1),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardLight,
        surfaceTintColor: Colors.transparent,
        indicatorColor: emeraldSoft,
        height: 68,
        elevation: 6,
        shadowColor: Colors.black12,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? emerald : mutedLight,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? emerald : mutedLight, size: 23);
        }),
      ),
    );
  }

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: Color(0xFF45B98A),
      onPrimary: Color(0xFF072218),
      primaryContainer: Color(0xFF1A3A2D),
      onPrimaryContainer: Color(0xFFD6F5E7),
      secondary: goldLight,
      onSecondary: Color(0xFF332100),
      secondaryContainer: Color(0xFF382C13),
      onSecondaryContainer: goldLight,
      surface: surfaceDark,
      onSurface: inkDark,
      onSurfaceVariant: mutedDark,
      outline: borderDark,
      error: Color(0xFFFF8A7A),
      onError: Color(0xFF3B0904),
    );

    final base = ThemeData.from(colorScheme: scheme, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: bgDark,
      textTheme: base.textTheme.apply(
        fontFamily: fontFamily,
        bodyColor: inkDark,
        displayColor: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0E3929),
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18.5,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
        iconTheme: IconThemeData(color: Colors.white),
      ),
      cardTheme: CardThemeData(
        color: surfaceDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderDark, width: 1),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: surfaceDarkElevated,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: inkDark,
        ),
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          color: inkDark,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surfaceDark,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: Color(0xFF1D4D3A),
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
        behavior: SnackBarBehavior.floating,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceDarkElevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF45B98A), width: 1.8),
        ),
        labelStyle: const TextStyle(fontFamily: fontFamily, color: mutedDark, fontWeight: FontWeight.w600),
        hintStyle: const TextStyle(fontFamily: fontFamily, color: mutedDark),
        prefixIconColor: Color(0xFF64D3A5),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF238A62),
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF7BE0B5),
          backgroundColor: surfaceDark,
          minimumSize: const Size(0, 46),
          side: const BorderSide(color: Color(0xFF3FA67E), width: 1.3),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF7BE0B5),
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.selected) ? const Color(0xFF238A62) : surfaceDarkElevated;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.selected) ? Colors.white : inkDark;
          }),
          side: const WidgetStatePropertyAll(BorderSide(color: borderDark)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceDarkElevated,
        selectedColor: const Color(0xFF238A62),
        disabledColor: surfaceDark,
        checkmarkColor: Colors.white,
        side: const BorderSide(color: borderDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          color: inkDark,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        textColor: inkDark,
        iconColor: Color(0xFF64D3A5),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: Color(0xFF45B98A),
        inactiveTrackColor: borderDark,
        thumbColor: Color(0xFF64D3A5),
      ),
      dividerTheme: const DividerThemeData(color: borderDark, thickness: 1),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceDark,
        surfaceTintColor: Colors.transparent,
        indicatorColor: const Color(0xFF1A3A2D),
        height: 68,
        elevation: 8,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? const Color(0xFF7BE0B5) : mutedDark,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? const Color(0xFF7BE0B5) : mutedDark, size: 23);
        }),
      ),
    );
  }
}
