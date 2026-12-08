import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Central styling: colors, fonts, field + button looks.
class AppTheme {
  static const Color seed = Color(0xFF2E7D57); // SaveBite green
  static const Color accent = Color(0xFF34C759); // neon light green
  static const Color headingDark = Color(0xFF234B3B); // deep green for headings
  static const Color background = Color(0xFFF7F3EE); // warm cream
  static const Color fieldBorder = Color(0xFFE3DED5);
  static const Color hintGrey = Color(0xFF8A8178);
  static const Color iconGrey = Color(0xFF6E665D);
  static const Color bodyGrey = Color(0xFF7A7168);

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
    );

    // Poppins for body text everywhere...
    final baseText = GoogleFonts.poppinsTextTheme();
    // ...Fredoka (chunky + fun) for headings.
    TextStyle heading(TextStyle? s) =>
        GoogleFonts.fredoka(textStyle: s, fontWeight: FontWeight.w600);

    final textTheme = baseText.copyWith(
      displayLarge: heading(baseText.displayLarge),
      displayMedium: heading(baseText.displayMedium),
      displaySmall: heading(baseText.displaySmall),
      headlineLarge: heading(baseText.headlineLarge),
      headlineMedium: heading(baseText.headlineMedium),
      headlineSmall: heading(baseText.headlineSmall),
      titleLarge: heading(baseText.titleLarge),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      textTheme: textTheme,

      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        foregroundColor: headingDark,
        titleTextStyle: heading(baseText.titleLarge)
            .copyWith(color: headingDark, fontSize: 20),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        floatingLabelBehavior:
            FloatingLabelBehavior.never, // labels stay inside
        hintStyle: GoogleFonts.poppins(color: hintGrey),
        labelStyle: GoogleFonts.poppins(color: hintGrey),
        prefixIconColor: iconGrey,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: fieldBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
      ),

      // ButtonStyle (not styleFrom) so we can lift the button on hover.
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(scheme.primary),
          foregroundColor: WidgetStatePropertyAll(scheme.onPrimary),
          minimumSize: const WidgetStatePropertyAll(Size.fromHeight(54)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          textStyle: WidgetStatePropertyAll(
            GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          // Higher elevation when the mouse hovers over it.
          elevation: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.hovered) ? 6 : 2,
          ),
          shadowColor: WidgetStatePropertyAll(seed.withValues(alpha: 0.5)),
          overlayColor: WidgetStatePropertyAll(
            Colors.white.withValues(alpha: 0.12),
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent, // coral "Sign Up" link
          textStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
