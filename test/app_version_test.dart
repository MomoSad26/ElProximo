import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:manigest/app_version.dart';

void main() {
  test('appVersion coincide con la versión de pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*([0-9.]+)\+\d+', multiLine: true).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec.yaml debe declarar version: X.Y.Z+N');
    expect(appVersion, match!.group(1));
  });
}
