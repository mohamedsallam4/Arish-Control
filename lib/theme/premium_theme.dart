// lib/theme/premium_theme.dart
import 'package:flutter/material.dart';

/// لوحة الألوان الأكاديمية التنفيذية (Executive Academic Palette)
class PremiumColors {
  // الألوان الملكية الأساسية
  static const Color royalNavy = Color(0xFF1E3A8A);
  static const Color deepSapphire = Color(0xFF0F172A);
  static const Color academicGold = Color(0xFFB45309);
  static const Color goldBright = Color(0xFFF59E0B);

  // ألوان الشعب الأكاديمية والـ KPIs
  static const Color csBlue = Color(0xFF2563EB);
  static const Color isTeal = Color(0xFF0D9488);
  static const Color itAmber = Color(0xFFD97706);
  static const Color successEmerald = Color(0xFF059669);
  static const Color dangerRuby = Color(0xFFDC2626);

  // ألوان الوضع الليلي الفاخر (Obsidian Midnight Mode)
  static const Color darkBg = Color(0xFF060B14);
  static const Color darkSurface = Color(0xFF0B1324);
  static const Color darkCard = Color(0xFF111C33);
  static const Color darkCardElevated = Color(0xFF172542);
  static const Color darkBorder = Color(0xFF233554);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);

  // ألوان الوضع النهاري الملكي (Royal Pearl & Sapphire Light Mode)
  static const Color lightBg = Color(0xFFEEF2F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightCardTint = Color(0xFFF8FAFC);
  static const Color lightBorder = Color(0xFFCBD5E1);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF475569);
}

class PremiumTheme {
  // ==================== الثيم النهاري الملكي (Royal Light Theme) ====================
  static ThemeData get lightTheme {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: PremiumColors.lightBg,
      colorScheme: const ColorScheme.light(
        primary: PremiumColors.royalNavy,
        onPrimary: Colors.white,
        secondary: PremiumColors.csBlue,
        onSecondary: Colors.white,
        tertiary: PremiumColors.isTeal,
        surface: PremiumColors.lightSurface,
        onSurface: PremiumColors.lightTextPrimary,
        error: PremiumColors.dangerRuby,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: PremiumColors.lightTextPrimary,
        displayColor: PremiumColors.lightTextPrimary,
      ),
      iconTheme: const IconThemeData(color: PremiumColors.lightTextSecondary),
      cardTheme: CardThemeData(
        color: PremiumColors.lightCard,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: PremiumColors.lightBorder, width: 1.2),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFE2E8F0),
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        labelStyle: const TextStyle(
          color: PremiumColors.lightTextSecondary,
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
        hintStyle: const TextStyle(
          color: Color(0xFF64748B),
          fontSize: 12,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: PremiumColors.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: PremiumColors.lightBorder, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: PremiumColors.csBlue, width: 2.0),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: const Color(0xFFF1F5F9),
        selectedColor: PremiumColors.csBlue.withOpacity(0.15),
        side: const BorderSide(color: PremiumColors.lightBorder),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          color: PremiumColors.lightTextPrimary,
          fontSize: 12,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 24,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: PremiumColors.lightBorder, width: 1.4),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PremiumColors.royalNavy,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: PremiumColors.royalNavy,
          backgroundColor: Colors.white,
          side: const BorderSide(color: PremiumColors.royalNavy, width: 1.3),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        ),
      ),
    );
  }

  // ==================== الثيم الليلي الفاخر (Obsidian Dark Theme) ====================
  static ThemeData get darkTheme {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: PremiumColors.darkBg,
      colorScheme: const ColorScheme.dark(
        primary: PremiumColors.csBlue,
        onPrimary: Colors.white,
        secondary: PremiumColors.goldBright,
        onSecondary: Colors.black,
        tertiary: PremiumColors.isTeal,
        surface: PremiumColors.darkSurface,
        onSurface: PremiumColors.darkTextPrimary,
        error: PremiumColors.dangerRuby,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: PremiumColors.darkTextPrimary,
        displayColor: PremiumColors.darkTextPrimary,
      ),
      iconTheme: const IconThemeData(color: PremiumColors.darkTextSecondary),
      cardTheme: CardThemeData(
        color: PremiumColors.darkCard,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: PremiumColors.darkBorder, width: 1.2),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: PremiumColors.darkBorder,
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF0A1120),
        labelStyle: const TextStyle(
          color: PremiumColors.darkTextSecondary,
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
        hintStyle: const TextStyle(
          color: Color(0xFF64748B),
          fontSize: 12,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: PremiumColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: PremiumColors.darkBorder, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: PremiumColors.goldBright, width: 1.8),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: const Color(0xFF172542),
        selectedColor: PremiumColors.goldBright.withOpacity(0.22),
        side: const BorderSide(color: PremiumColors.darkBorder),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          color: PremiumColors.darkTextPrimary,
          fontSize: 12,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: PremiumColors.darkCard,
        surfaceTintColor: Colors.transparent,
        elevation: 24,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: PremiumColors.darkBorder, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PremiumColors.csBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF60A5FA),
          side: const BorderSide(color: Color(0xFF3B82F6), width: 1.3),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        ),
      ),
    );
  }
}

/// ويدجت كارت تفاعلي فخم يدعم أنيميشن الارتفاع، التدرج اللوني، والإضاءة عند مرور الماوس
class PremiumHoverCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color accentColor;
  final EdgeInsetsGeometry padding;
  final bool showTopAccentBar;

  const PremiumHoverCard({
    super.key,
    required this.child,
    this.onTap,
    this.accentColor = PremiumColors.csBlue,
    this.padding = const EdgeInsets.all(16.0),
    this.showTopAccentBar = true,
  });

  @override
  State<PremiumHoverCard> createState() => _PremiumHoverCardState();
}

class _PremiumHoverCardState extends State<PremiumHoverCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseBorder = isDark
        ? PremiumColors.darkBorder
        : widget.accentColor.withOpacity(0.22);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          transform: Matrix4.identity()
            ..translate(0.0, _isHovered ? -4.0 : 0.0),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [
                      _isHovered
                          ? Color.alphaBlend(
                              widget.accentColor.withOpacity(0.12),
                              PremiumColors.darkCard,
                            )
                          : PremiumColors.darkCard,
                      const Color(0xFF0C1526),
                    ]
                  : [
                      Colors.white,
                      _isHovered
                          ? Color.alphaBlend(
                              widget.accentColor.withOpacity(0.06),
                              Colors.white,
                            )
                          : const Color(0xFFF8FAFC),
                    ],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _isHovered
                  ? widget.accentColor
                  : baseBorder,
              width: _isHovered ? 1.8 : 1.2,
            ),
            boxShadow: [
              if (_isHovered)
                BoxShadow(
                  color: widget.accentColor.withOpacity(isDark ? 0.28 : 0.18),
                  blurRadius: 20,
                  spreadRadius: 1,
                  offset: const Offset(0, 8),
                )
              else
                BoxShadow(
                  color: isDark
                      ? Colors.black.withOpacity(0.35)
                      : const Color(0xFF1E3A8A).withOpacity(0.06),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showTopAccentBar)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: _isHovered ? 4.5 : 3.5,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        widget.accentColor,
                        widget.accentColor.withOpacity(0.35),
                      ],
                    ),
                  ),
                ),
              Flexible(
                child: Padding(
                  padding: widget.padding,
                  child: widget.child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// حاوية بانل فخمة للأقسام الكبرى (تستخدم في لوحة القيادة والجداول)
class PremiumSectionPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? accentBorderColor;

  const PremiumSectionPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16.0),
    this.accentBorderColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: isDark ? PremiumColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accentBorderColor ??
              (isDark ? PremiumColors.darkBorder : PremiumColors.lightBorder),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.30)
                : const Color(0xFF1E3A8A).withOpacity(0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}