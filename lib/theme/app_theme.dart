// Design tokens taken from the approved UI preview
// ("Tracker App UI Preview.html"): teal brand, soft teal page accents,
// white surfaces with hairline borders, pill buttons and 20px cards.
import 'package:material_ui/material_ui.dart';

class AppColors {
  const AppColors._();

  static const teal = Color(0xFF0F766E);
  static const tealDark = Color(0xFF0B5C56);
  static const tealBright = Color(0xFF12857B);
  static const tealSoft = Color(0xFFE0F2F0);

  static const page = Color(0xFFF6FAF9);
  static const pageOuter = Color(0xFFE7EFED);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF14201D);
  static const muted = Color(0xFF64746F);
  static const line = Color(0xFFDFE9E6);

  static const greenBg = Color(0xFFD3F8DF);
  static const greenFg = Color(0xFF027A48);
  static const blueBg = Color(0xFFE0EAFF);
  static const blueFg = Color(0xFF175CD3);
  static const amberBg = Color(0xFFFEF0C7);
  static const amberFg = Color(0xFFB54708);
  static const redBg = Color(0xFFFEE4E2);
  static const redFg = Color(0xFFB42318);
  static const red = Color(0xFFD92D20);

  /// Brand gradient used by the role/login hero and dashboard headers.
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [tealBright, teal, tealDark],
  );
}

class AppText {
  const AppText._();

  static const screenTitle = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );
  static const sectionTitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );
  static const cardTitle = TextStyle(
    fontSize: 15.5,
    fontWeight: FontWeight.w600,
    color: AppColors.ink,
  );
  static const body = TextStyle(
    fontSize: 14,
    color: AppColors.ink,
    height: 1.45,
  );
  static const small = TextStyle(
    fontSize: 13,
    color: AppColors.muted,
    height: 1.45,
  );
  static const label = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.ink,
  );
  static const btn = TextStyle(
    fontSize: 15.5,
    fontWeight: FontWeight.w600,
  );
}

class AppTheme {
  const AppTheme._();

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.teal,
      primary: AppColors.teal,
      secondary: const Color(0xFFF59E0B),
      surface: AppColors.surface,
      error: AppColors.red,
    );

    const pill = StadiumBorder();
    const hairline = BorderSide(color: AppColors.line, width: 1.5);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.page,
      canvasColor: AppColors.page,
      textTheme: const TextTheme(
        bodyLarge: AppText.body,
        bodyMedium: AppText.body,
        bodySmall: AppText.small,
        titleLarge: AppText.screenTitle,
        titleMedium: AppText.cardTitle,
        titleSmall: AppText.label,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.page,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppText.screenTitle,
        iconTheme: IconThemeData(color: AppColors.ink, size: 23),
        actionsIconTheme: IconThemeData(color: AppColors.ink, size: 23),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.teal,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.teal.withValues(alpha: 0.4),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(52),
          textStyle: AppText.btn,
          shape: pill,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: const Size.fromHeight(52),
          textStyle: AppText.btn,
          side: hairline,
          shape: pill,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.teal,
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: const TextStyle(fontSize: 14.5, color: AppColors.muted),
        labelStyle: const TextStyle(fontSize: 14, color: AppColors.muted),
        prefixIconColor: AppColors.muted,
        suffixIconColor: AppColors.muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: hairline,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: hairline,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.teal, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.red, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.red, width: 1.5),
        ),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.teal,
        disabledColor: AppColors.surface,
        side: hairline,
        shape: StadiumBorder(),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.muted,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        showCheckmark: false,
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surface,
        selectedItemColor: AppColors.teal,
        unselectedItemColor: AppColors.muted,
        selectedLabelStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: AppColors.surface,
        width: 292,
        shape: RoundedRectangleBorder(),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.line,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.ink,
        contentTextStyle: const TextStyle(fontSize: 14, color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        insetPadding: const EdgeInsets.all(16),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        titleTextStyle: AppText.sectionTitle.copyWith(fontSize: 17),
        contentTextStyle: AppText.body,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.teal,
        foregroundColor: Colors.white,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.teal,
        linearTrackColor: AppColors.line,
        linearMinHeight: 8,
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: AppColors.teal,
        textColor: AppColors.ink,
      ),
    );
  }
}
