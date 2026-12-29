import 'package:flutter_test/flutter_test.dart';
import 'package:nasser_soft/database/app_database.dart';

void main() {
  group('cost center name validation', () {
    test('trims surrounding whitespace', () {
      expect(normalizeCostCenterName('  المبيعات  '), 'المبيعات');
    });

    test('rejects an empty name', () {
      expect(() => normalizeCostCenterName('   '), throwsArgumentError);
    });

    test('rejects names longer than 80 characters', () {
      expect(() => normalizeCostCenterName('م' * 81), throwsArgumentError);
    });

    test('accepts a name at the 80 character limit', () {
      expect(normalizeCostCenterName('م' * 80).length, 80);
    });
  });
}
