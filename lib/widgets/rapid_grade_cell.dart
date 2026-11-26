// lib/widgets/rapid_grade_cell.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/premium_theme.dart';

/// خلية رصد درجات ذكية تحاكي جداول Excel:
/// - تدعم التنقل السريع عبر Enter (للصف التالي)، Tab / Shift+Tab، والأسهم الأربعة
/// - تحدد النص تلقائياً عند التركيز لسهولة الكتابة المباشرة دون مسح يدوي
/// - تلوّن الإطار بالأحمر الفوري عند تجاوز النهاية العظمى
class RapidSpreadsheetCell extends StatefulWidget {
  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;
  final double maxVal;
  final bool isReadOnly;
  final ValueChanged<double?> onValidChanged;
  final VoidCallback onNavigateDown;
  final VoidCallback onNavigateUp;
  final VoidCallback onNavigateNextCol;
  final VoidCallback onNavigatePrevCol;

  const RapidSpreadsheetCell({
    super.key,
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.maxVal,
    required this.isReadOnly,
    required this.onValidChanged,
    required this.onNavigateDown,
    required this.onNavigateUp,
    required this.onNavigateNextCol,
    required this.onNavigatePrevCol,
  });

  @override
  State<RapidSpreadsheetCell> createState() => _RapidSpreadsheetCellState();
}

class _RapidSpreadsheetCellState extends State<RapidSpreadsheetCell> {
  bool _isOutOfRange = false;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant RapidSpreadsheetCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_handleFocusChange);
      widget.focusNode.addListener(_handleFocusChange);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_handleFocusChange);
    super.dispose();
  }

  void _handleFocusChange() {
    if (!mounted) return;
    setState(() {
      _isFocused = widget.focusNode.hasFocus;
    });
    if (widget.focusNode.hasFocus && widget.controller.text.isNotEmpty) {
      widget.controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.controller.text.length,
      );
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final key = event.logicalKey;

    // Enter ينتقل للخلية التالية أسفل نفس العمود مثل Excel
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      widget.onNavigateDown();
      return KeyEventResult.handled;
    }

    // السهم لأسفل / لأعلى للتنقل الرأسي الفوري بين الطلاب
    if (key == LogicalKeyboardKey.arrowDown) {
      widget.onNavigateDown();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      widget.onNavigateUp();
      return KeyEventResult.handled;
    }

    // Tab و Shift+Tab للتنقل الأفقي السريع
    if (key == LogicalKeyboardKey.tab) {
      final isShift = HardwareKeyboard.instance.isShiftPressed;
      if (isShift) {
        widget.onNavigatePrevCol();
      } else {
        widget.onNavigateNextCol();
      }
      return KeyEventResult.handled;
    }

    // في الواجهة العربية RTL: السهم الأيسر ينتقل للعمود التالي يساراً، والأيمن للعمود السابق يميناً
    if (key == LogicalKeyboardKey.arrowLeft) {
      widget.onNavigateNextCol();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      widget.onNavigatePrevCol();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 90,
      child: Focus(
        onKeyEvent: _handleKeyEvent,
        child: TextField(
          controller: widget.controller,
          focusNode: widget.focusNode,
          enabled: !widget.isReadOnly,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: _isOutOfRange ? PremiumColors.dangerRuby : null,
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: widget.label,
            labelStyle: TextStyle(
              fontSize: 10.5,
              color: _isOutOfRange
                  ? PremiumColors.dangerRuby
                  : (_isFocused
                      ? PremiumColors.goldBright
                      : (widget.isReadOnly ? Colors.grey : null)),
            ),
            filled: true,
            fillColor: _isFocused
                ? PremiumColors.goldBright.withOpacity(0.12)
                : null,
            enabledBorder: _isOutOfRange
                ? OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                        color: PremiumColors.dangerRuby, width: 2),
                  )
                : null,
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                color: _isOutOfRange
                    ? PremiumColors.dangerRuby
                    : PremiumColors.goldBright,
                width: 2.2,
              ),
            ),
            prefixIcon: widget.isReadOnly
                ? const Icon(Icons.lock_outline_rounded,
                    size: 12, color: Colors.grey)
                : null,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          ),
          onChanged: (txt) {
            if (widget.isReadOnly) return;
            final clean = txt.trim();
            if (clean.isEmpty) {
              setState(() => _isOutOfRange = false);
              widget.onValidChanged(null);
              return;
            }
            final parsed = double.tryParse(clean);
            if (parsed != null && parsed <= widget.maxVal && parsed >= 0) {
              setState(() => _isOutOfRange = false);
              widget.onValidChanged(parsed);
            } else {
              setState(() => _isOutOfRange = true);
            }
          },
        ),
      ),
    );
  }
}