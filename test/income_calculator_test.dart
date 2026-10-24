import 'package:flutter_test/flutter_test.dart';
import 'package:manigest/data/app_database.dart';
import 'package:manigest/utils/income_calculator.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/test_database.dart';

void main() {
  final db = AppDatabase.instance;
  final now = DateTime(2026, 10, 24, 13);

  group('IncomePeriod.boundsFor', () {
    test('Hoy cubre el día natural', () {
      expect(IncomePeriod.hoy.boundsFor(now), (DateTime(2026, 10, 24), DateTime(2026, 10, 25)));
    });

    test('Semanal va de lunes a lunes', () {
      expect(IncomePeriod.semanal.boundsFor(now), (DateTime(2026, 10, 19), DateTime(2026, 10, 26)));
    });

    test('Mensual cubre el mes natural, también en diciembre', () {
      expect(IncomePeriod.mensual.boundsFor(now), (DateTime(2026, 10, 1), DateTime(2026, 11, 1)));
      expect(IncomePeriod.mensual.boundsFor(DateTime(2026, 12, 31)).$2, DateTime(2027, 1, 1));
    });
  });

  group('getIncomeBetween (SQL)', () {
    setUpAll(useTemporaryDatabaseDirectory);

    setUp(() async {
      await db.close();
      await databaseFactory.deleteDatabase(await db.databaseFilePath());
      final clientId = await db.saveClient(nombre: 'Ana');
      final raw = await db.database;
      // Same dataset the former in-memory calculator was tested with.
      final rows = <(String, String?, num, bool)>[
        ('Terminada', '2026-10-24 09:30:00', 125.0, false),
        ('Terminada', '2026-10-23 15:00:00', 80, false),
        ('Terminada', '2026-10-19 08:00:00', 35.5, false),
        ('Terminada', '2026-10-18 23:59:59', 500, false),
        ('Cancelada', '2026-10-24 10:00:00', 999, false),
        ('No_asistio', '2026-10-24 10:00:00', 999, false),
        ('Pendiente_de_cerrar', null, 999, false),
        ('Programada', null, 999, false),
        ('Terminada', null, 999, false),
        // Hidden while its Undo is pending: must not count.
        ('Terminada', '2026-10-24 11:00:00', 999, true),
      ];
      for (final (status, closedAt, total, hidden) in rows) {
        await raw.insert('citas', {
          'clienta_id': clientId,
          'fecha_hora': '2026-10-01 10:00:00',
          'precio_total': total,
          'estado': status,
          'creada_en': '2026-09-01 10:00:00',
          'cerrada_en': closedAt,
          'oculto': hidden ? 1 : 0,
        });
      }
    });

    tearDown(db.close);

    Future<double> incomeFor(IncomePeriod period) {
      final (start, end) = period.boundsFor(now);
      return db.getIncomeBetween(start, end);
    }

    test('Hoy solo suma las terminadas hoy', () async {
      expect(await incomeFor(IncomePeriod.hoy), 125);
    });

    test('Semanal usa la fecha de cierre de lunes a domingo', () async {
      expect(await incomeFor(IncomePeriod.semanal), 240.5);
    });

    test('Mensual incluye todas las terminadas de octubre', () async {
      expect(await incomeFor(IncomePeriod.mensual), 740.5);
    });
  });
}
