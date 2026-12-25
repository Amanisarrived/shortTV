import 'package:flutter/services.dart';

class HapticUtils {
  // Light tap — card press
  static void light() {
    HapticFeedback.lightImpact();
  }

  // Medium — button press
  static void medium() {
    HapticFeedback.mediumImpact();
  }

  // Heavy — important action
  static void heavy() {
    HapticFeedback.heavyImpact();
  }

  // Selection — nav bar switch
  static void selection() {
    HapticFeedback.selectionClick();
  }
}
