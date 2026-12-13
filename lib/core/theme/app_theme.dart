import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_typography.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get light => ThemeData(
        useMaterial3: true,
        fontFamily: 'Rabar',
        brightness: Brightness.light,
        scaffoldBackgroundColor: AppColors.backgroundLight,
        colorScheme: const ColorScheme.light(
          primary: AppColors.primary,
          secondary: AppColors.primaryLight,
          surface: AppColors.surfaceLight,
          onPrimary: AppColors.textOnPrimary,
          onSurface: AppColors.textDark,
          error: AppColors.error,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          titleTextStyle: AppTypography.headingSm.copyWith(
            color: AppColors.textDark,
          ),
          iconTheme: const IconThemeData(color: AppColors.textDark),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.surfaceLightSecondary,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.cardBorderLight, width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.error, width: 1),
          ),
          hintStyle: AppTypography.bodyMd.copyWith(color: AppColors.textLight),
          labelStyle: AppTypography.labelMd.copyWith(color: AppColors.textMedium),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: AppTypography.button,
          ),
        ),
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          elevation: 0,
          backgroundColor: AppColors.surfaceLight,
          selectedItemColor: AppColors.primary,
          unselectedItemColor: AppColors.textLight,
          type: BottomNavigationBarType.fixed,
          showUnselectedLabels: true,
        ),
        dividerTheme: const DividerThemeData(
          color: AppColors.dividerLight,
          thickness: 1,
          space: 0,
        ),
        datePickerTheme: DatePickerThemeData(
          elevation: 0,
          shadowColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          backgroundColor: AppColors.surfaceLight,
          rangePickerElevation: 0,
          rangePickerShadowColor: Colors.transparent,
          rangePickerSurfaceTintColor: Colors.transparent,
          rangePickerBackgroundColor: AppColors.surfaceLight,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: AppColors.cardBorderLight),
          ),
          headerHeadlineStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
          headerHelpStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          weekdayStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textMedium,
          ),
          dayStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          yearStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        timePickerTheme: TimePickerThemeData(
          elevation: 0,
          backgroundColor: AppColors.surfaceLight,
          dialBackgroundColor: AppColors.surfaceLightSecondary,
          hourMinuteColor: AppColors.surfaceLightSecondary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: AppColors.cardBorderLight),
          ),
          helpTextStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          hourMinuteTextStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 36,
            fontWeight: FontWeight.bold,
          ),
          dayPeriodTextStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      );

  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        fontFamily: 'Rabar',
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.backgroundDark,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.primary,
          secondary: AppColors.primaryLight,
          surface: AppColors.surfaceDark,
          onPrimary: AppColors.textOnPrimary,
          onSurface: AppColors.textDarkBg,
          error: AppColors.error,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          titleTextStyle: AppTypography.headingSm.copyWith(
            color: AppColors.textDarkBg,
          ),
          iconTheme: const IconThemeData(color: AppColors.textDarkBg),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.surfaceDarkSecondary,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.cardBorderDark, width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.error, width: 1),
          ),
          hintStyle: AppTypography.bodyMd.copyWith(color: AppColors.textLightDarkBg),
          labelStyle: AppTypography.labelMd.copyWith(color: AppColors.textMediumDarkBg),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: AppTypography.button,
          ),
        ),
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          elevation: 0,
          backgroundColor: AppColors.surfaceDark,
          selectedItemColor: AppColors.primaryLight,
          unselectedItemColor: AppColors.textLightDarkBg,
          type: BottomNavigationBarType.fixed,
          showUnselectedLabels: true,
        ),
        dividerTheme: const DividerThemeData(
          color: AppColors.dividerDark,
          thickness: 1,
          space: 0,
        ),
        datePickerTheme: DatePickerThemeData(
          elevation: 0,
          shadowColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          backgroundColor: AppColors.surfaceDark,
          rangePickerElevation: 0,
          rangePickerShadowColor: Colors.transparent,
          rangePickerSurfaceTintColor: Colors.transparent,
          rangePickerBackgroundColor: AppColors.surfaceDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: AppColors.cardBorderDark),
          ),
          headerHeadlineStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
          headerHelpStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          weekdayStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textMediumDarkBg,
          ),
          dayStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          yearStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        timePickerTheme: TimePickerThemeData(
          elevation: 0,
          backgroundColor: AppColors.surfaceDark,
          dialBackgroundColor: AppColors.surfaceDarkSecondary,
          hourMinuteColor: AppColors.surfaceDarkSecondary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: AppColors.cardBorderDark),
          ),
          helpTextStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          hourMinuteTextStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 36,
            fontWeight: FontWeight.bold,
          ),
          dayPeriodTextStyle: const TextStyle(
            fontFamily: 'Rabar',
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
}