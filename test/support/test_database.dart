import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Usa SQLite de escritorio con una carpeta temporal propia de cada archivo de pruebas,
/// para que los archivos que corren en paralelo no compartan `manigest.db`.
Future<void> useTemporaryDatabaseDirectory() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final directory = await Directory.systemTemp.createTemp('nailstudio_test_');
  await databaseFactory.setDatabasesPath(directory.path);
}

/// SQLite corre en un isolate real: alterna tiempo real y frames hasta que [finder] aparezca.
Future<void> pumpUntilFound(WidgetTester tester, Finder finder, {int attempts = 40}) async {
  for (var attempt = 0; attempt < attempts && finder.evaluate().isEmpty; attempt++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Deja que terminen las consultas pendientes antes de desmontar la app.
Future<void> unmountApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
  await tester.pump();
}
