import 'package:flutter/material.dart';

const kGreen = Color(0xFF4CAF50);
const kGreenDark = Color(0xFF2E7D32);
const kGreenLight = Color(0xFFE8F5E9);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: kGreen)
      .copyWith(primary: const Color(0xFF388E3C), onPrimary: Colors.white);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF6F8F6),
    // แถบหัวสีเขียวเหมือนกันทุกหน้า
    appBarTheme: const AppBarTheme(
      backgroundColor: kGreen,
      foregroundColor: Colors.white,
      elevation: 3,
      scrolledUnderElevation: 3,
      centerTitle: false,
      titleTextStyle: TextStyle(
          fontSize: 22, fontWeight: FontWeight.w500, color: Colors.white),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: kGreenLight,
      selectedIconTheme: IconThemeData(color: kGreenDark, size: 28),
      unselectedIconTheme: IconThemeData(color: Colors.black54, size: 26),
      selectedLabelTextStyle:
          TextStyle(color: kGreenDark, fontWeight: FontWeight.bold, fontSize: 13),
      unselectedLabelTextStyle: TextStyle(color: Colors.black54, fontSize: 13),
    ),
    cardTheme: CardThemeData(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
