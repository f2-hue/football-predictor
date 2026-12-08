import 'package:flutter_test/flutter_test.dart';
import 'package:football_predictor_app/core/updater.dart';

void main() {
  test('version comparison is numeric, not alphabetic', () {
    expect(compareVersions('1.0.10', '1.0.9'), 1);
    expect(compareVersions('v1.2.0', '1.2.0'), 0);
    expect(compareVersions('1.0.0', '1.0.1'), -1);
    expect(compareVersions('2.0', '1.9.99'), 1);
  });
}
