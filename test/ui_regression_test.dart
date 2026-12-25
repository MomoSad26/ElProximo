import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:manigest/core/theme/app_colors.dart';
import 'package:manigest/data/app_database.dart';
import 'package:manigest/main.dart';
import 'package:manigest/utils/date_utils_es.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/test_database.dart';

void main() {
  final db = AppDatabase.instance;

  setUpAll(() async {
    await useTemporaryDatabaseDirectory();
    await initializeDateFormatting('es');
  });

  setUp(() async {
    await db.close();
    await databaseFactory.deleteDatabase(await db.databaseFilePath());
  });

  tearDown(db.close);

  Future<void> startApp(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const ManiGestApp(enableOverdueTimer: false));
    await pumpUntilFound(tester, find.byKey(const ValueKey('menu-Inicio')));
  }

  Future<void> openSection(WidgetTester tester, String section, Finder ready) async {
    await tester.tap(find.byKey(ValueKey('menu-$section')));
    await pumpUntilFound(tester, ready);
  }

  testWidgets('Agenda: el número de citas usa texto oscuro sobre el acento claro', (tester) async {
    final now = DateTime.now();
    final date = DateTime(now.year, now.month, now.day, 23, 59);
    await tester.runAsync(() async {
      final clientId = await db.saveClient(nombre: 'Ana');
      final serviceId = await db.saveService(nombre: 'Gel', precio: 20);
      await db.saveAppointment(clientId: clientId, dateTime: date, serviceIds: [serviceId], total: 20);
    });
    await startApp(tester);

    final badge = find.byKey(ValueKey('agenda-count-${dateKey(date)}'));
    await openSection(tester, 'Agenda', badge);
    final text = tester.widget<Text>(find.descendant(of: badge, matching: find.text('1')));
    expect(text.style?.color, AppColors.onAccent);

    await unmountApp(tester);
  });

  testWidgets('Clientes: las archivadas se ocultan hasta pulsar «Mostrar archivadas»', (tester) async {
    await tester.runAsync(() async {
      await db.saveClient(nombre: 'Activa Ana');
      await db.saveClient(nombre: 'Archivada Berta', activa: false);
    });
    await startApp(tester);

    await openSection(tester, 'Clientes', find.text('Activa Ana'));
    expect(find.text('Archivada Berta'), findsNothing);

    await tester.tap(find.text('Mostrar archivadas (1)'));
    await tester.pump();
    expect(find.text('Archivada Berta'), findsOneWidget);
    expect(find.text('Archivada'), findsOneWidget);

    await unmountApp(tester);
  });

  testWidgets('Editar cita: el calendario abre en la fecha de la cita y avisa de solapamientos', (tester) async {
    await tester.runAsync(() async {
      final ana = await db.saveClient(nombre: 'Ana');
      final eva = await db.saveClient(nombre: 'Eva');
      final serviceId = await db.saveService(nombre: 'Gel', precio: 20);
      await db.saveAppointment(clientId: ana, dateTime: DateTime(2030, 4, 5, 10, 30), serviceIds: [serviceId], total: 20);
      await db.saveAppointment(clientId: eva, dateTime: DateTime(2030, 4, 5, 11), serviceIds: [serviceId], total: 20);
    });
    await startApp(tester);

    await openSection(tester, 'Citas', find.text('Ana'));
    await tester.tap(find.text('Ana'));
    await pumpUntilFound(tester, find.text('Editar cita'));
    await tester.tap(find.text('Editar cita'));
    await pumpUntilFound(tester, find.text('05/04/2030'));

    await tester.tap(find.text('05/04/2030'));
    await tester.pumpAndSettle();
    expect(find.text('abril de 2030'), findsOneWidget, reason: 'antes se abría siempre en el mes actual');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Guardar cita'));
    await tester.tap(find.text('Guardar cita'));
    await pumpUntilFound(tester, find.text('Ya tienes una cita cerca de esa hora'));
    expect(find.textContaining('11:00 AM · Eva'), findsOneWidget);
    await tester.tap(find.text('Cambiar hora'));
    await tester.pump();
    expect(find.text('Guardar cita'), findsOneWidget, reason: 'sigue en el formulario sin guardar');

    await unmountApp(tester);
  });

  testWidgets('Agregar cita: los turnos configurados se muestran en 12 h', (tester) async {
    await tester.runAsync(() async {
      final weekday = DateTime.now().weekday;
      await db.saveSettings({'turnos_configurados': '{"$weekday":["23:00"]}'});
      await db.saveService(nombre: 'Gel', precio: 20);
    });
    await startApp(tester);

    await openSection(tester, 'Citas', find.text('Agregar cita'));
    await tester.tap(find.text('Agregar cita').first);
    await pumpUntilFound(tester, find.text('Turnos configurados'));

    expect(find.text('11:00 PM'), findsOneWidget);
    expect(find.text('23:00'), findsNothing);

    await unmountApp(tester);
  });
}

