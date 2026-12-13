import 'package:flutter_test/flutter_test.dart';
import 'package:ocushield/services/screening_classification.dart';

void main() {
  group('ScreeningClassifier.overall', () {
    test('does not classify two unmeasured eyes as normal or abnormal', () {
      expect(
        ScreeningClassifier.overall('Not Measured', 'Not Measured'),
        OverallScreeningClassification.notMeasured,
      );
    });

    test('keeps a single measured eye partial', () {
      expect(
        ScreeningClassifier.overall('Redness detected', 'Not Measured'),
        OverallScreeningClassification.partial,
      );
    });

    test('uses both valid eye results for an overall classification', () {
      expect(
        ScreeningClassifier.overall('Normal', 'Redness detected'),
        OverallScreeningClassification.rednessDetected,
      );
    });
  });
}
