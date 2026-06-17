import 'package:flutter_test/flutter_test.dart';

import 'package:pertemuan5/main.dart';

void main() {
  test('formats solve times', () {
    expect(formatTime(8.326), '8.33');
    expect(formatTime(65.7), '1:05.70');
  });
}
