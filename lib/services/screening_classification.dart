enum ScreeningClassification { normal, rednessDetected, unavailable }

enum OverallScreeningClassification {
  normal,
  rednessDetected,
  partial,
  notMeasured,
}

class ScreeningClassifier {
  static ScreeningClassification fromModelLabel(String label) {
    final normalized = label.trim().toLowerCase();
    if (normalized == 'normal') return ScreeningClassification.normal;
    if (normalized == 'redness' ||
        normalized == 'redness detected' ||
        normalized.contains('redness')) {
      return ScreeningClassification.rednessDetected;
    }
    return ScreeningClassification.unavailable;
  }

  static String displayLabel(String label) {
    return switch (fromModelLabel(label)) {
      ScreeningClassification.normal => 'Normal',
      ScreeningClassification.rednessDetected => 'Redness detected',
      ScreeningClassification.unavailable => 'Not measured',
    };
  }

  static OverallScreeningClassification overall(String left, String right) {
    final leftResult = fromModelLabel(left);
    final rightResult = fromModelLabel(right);
    if (leftResult == ScreeningClassification.unavailable &&
        rightResult == ScreeningClassification.unavailable) {
      return OverallScreeningClassification.notMeasured;
    }
    if (leftResult == ScreeningClassification.unavailable ||
        rightResult == ScreeningClassification.unavailable) {
      return OverallScreeningClassification.partial;
    }
    if (leftResult == ScreeningClassification.rednessDetected ||
        rightResult == ScreeningClassification.rednessDetected) {
      return OverallScreeningClassification.rednessDetected;
    }
    return OverallScreeningClassification.normal;
  }
}
