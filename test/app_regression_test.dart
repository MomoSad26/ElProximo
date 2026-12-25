import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:manigest/data/app_database.dart';
import 'package:manigest/main.dart';
import 'package:manigest/models/appointment_status.dart';

import 'support/test_database.dart';

void main() {
  final db = AppDatabase.instance;
  late String databasePath;

  setUpAll(() async {
    await useTemporaryDatabaseDirectory();
    await initializeDateFormatting('es');
    databasePath = await db.databaseFilePath();
  });

  setUp(() async {
    await db.close();
    await databaseFactory.deleteDatabase(databasePath);
    await db.database;
  });

  tearDown(() async {
    await db.close();
    await databaseFactory.deleteDatabase(databasePath);
  });

  test('clientas: guarda datos y elimina físicamente solo si no tienen historial', () async {
    final clientId = await db.saveClient(
      nombre: '  Ana Pérez  ',
      telefono: '+5355512345',
      codigoPais: '+53',
      telefonoLocal: '55512345',
      notificarWhatsapp: true,
    );

    final client = await db.getClient(clientId);
    expect(client?.name, 'Ana Pérez');
    expect(client?.phone, '+5355512345');
    expect(client?.notifyWhatsapp, isTrue);

    await db.hideClient(clientId);
    await db.finalizeClientDelete(clientId);
    expect(await db.getClient(clientId), isNull);
  });

  test('catálogo: normaliza nombres y conserva los servicios inactivos', () async {
    final serviceId = await db.saveService(nombre: 'Manicura clásica', precio: 25);

    expect(await db.isServiceNameDuplicate('MANICURA CLASICA'), isTrue);

    await db.setServiceActive(serviceId, false);
    expect(await db.getServices(activeOnly: true), isEmpty);
    expect((await db.getService(serviceId))?.active, isFalse);
    expect((await db.getServices()).single.name, 'Manicura clásica');
  });

  test('citas: conserva snapshots de servicios y clientas con historial', () async {
    final clientId = await db.saveClient(nombre: 'Lucía');
    final serviceId = await db.saveService(nombre: 'Gel', precio: 20);
    final appointmentId = await db.saveAppointment(
      clientId: clientId,
      dateTime: DateTime(2030, 4, 5, 10, 30),
      serviceIds: [serviceId],
      total: 20,
      nota: 'Prueba de regresión',
    );

    expect((await db.getAppointment(appointmentId))?.status, AppointmentStatus.programada);
    var snapshots = await db.getAppointmentServices(appointmentId);
    expect(snapshots.single.name, 'Gel');
    expect(snapshots.single.price, 20);

    await db.saveService(id: serviceId, nombre: 'Gel premium', precio: 30);
    snapshots = await db.getAppointmentServices(appointmentId);
    expect(snapshots.single.name, 'Gel');
    expect(snapshots.single.price, 20);

    await db.hideClient(clientId);
    await db.finalizeClientDelete(clientId);
    final removedClient = await db.getClient(clientId);
    expect(removedClient, isNull);
    final preservedAppointment = await db.getAppointment(appointmentId);
    expect(preservedAppointment?.clientName, 'Ana Pérez');
    expect(preservedAppointment?.clientDeleted, isTrue);

    await db.close();
    final restoredAppointment = await db.getAppointment(appointmentId);
    expect(restoredAppointment, isNotNull);
    expect((await db.getAppointmentServices(appointmentId)).single.name, 'Gel');
  });

  test('persistencia: ajustes y registros sobreviven al cierre de la base', () async {
    await db.saveSettings({'nombre_negocio': 'Estudio de uñas'});
    final clientId = await db.saveClient(nombre: 'María');

    await db.close();

    expect((await db.getSettings())['nombre_negocio'], 'Estudio de uñas');
    expect((await db.getClient(clientId))?.name, 'María');
  });

  testWidgets('Inicio muestra citas compactas y solo dos accesos rápidos', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const ManiGestApp(enableOverdueTimer: false));

    for (var attempt = 0;
        attempt < 20 && find.byKey(const ValueKey('menu-Inicio')).evaluate().isEmpty;
        attempt++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 50));
    }

    await tester.tap(find.byKey(const ValueKey('menu-Inicio')));
    for (var attempt = 0;
        attempt < 20 && find.text('Accesos rápidos').evaluate().isEmpty;
        attempt++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.text('Citas de hoy'), findsOneWidget);
    expect(find.text('No tienes citas hoy'), findsOneWidget);
    expect(find.text('Accesos rápidos'), findsOneWidget);
    expect(find.text('Agregar cita'), findsOneWidget);
    expect(find.text('Agregar clienta'), findsOneWidget);
    expect(find.text('Citas'), findsOneWidget);
    expect(find.text('Compartir catálogo'), findsNothing);
    expect(find.text('Resumen semanal'), findsOneWidget);
    expect(find.text('Próxima cita'), findsNothing);
    expect(find.textContaining('pendiente de cerrar'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('navegación: la barra inferior mantiene seis secciones y cambia de pantalla', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const ManiGestApp(enableOverdueTimer: false));

    // SQLite usa un isolate real; alternar tiempo real y frames sin pumpAndSettle.
    for (var attempt = 0;
        attempt < 20 && find.byKey(const ValueKey('menu-Inicio')).evaluate().isEmpty;
        attempt++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 50));
    }

    const sections = ['Inicio', 'Agenda', 'Citas', 'Clientes', 'Catálogo', 'Ajustes'];
    for (final section in sections) {
      expect(find.byKey(ValueKey('menu-$section')), findsOneWidget);
    }

    await tester.tap(find.byKey(const ValueKey('menu-Clientes')));
    for (var attempt = 0;
        attempt < 20 && find.text('Buscar por nombre o teléfono').evaluate().isEmpty;
        attempt++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Buscar por nombre o teléfono'), findsOneWidget);
    expect(find.text('Volver'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('menu-Inicio')));
    for (var attempt = 0;
        attempt < 20 && find.text('Accesos rápidos').evaluate().isEmpty;
        attempt++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Accesos rápidos'), findsOneWidget);
    expect(find.byKey(const ValueKey('main-bottom-navigation')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

}
