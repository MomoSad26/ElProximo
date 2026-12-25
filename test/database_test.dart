import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:manigest/data/app_database.dart';
import 'package:manigest/models/appointment_status.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/test_database.dart';

void main() {
  final db = AppDatabase.instance;
  late String databasePath;

  setUpAll(() async {
    await useTemporaryDatabaseDirectory();
    databasePath = await db.databaseFilePath();
  });

  setUp(() async {
    await db.close();
    await databaseFactory.deleteDatabase(databasePath);
  });

  tearDown(db.close);

  test('migración: una base v1 sin columnas nuevas se actualiza sin perder datos', () async {
    // Schema of an early build: no split phone fields, no manual WhatsApp flag.
    final old = await databaseFactory.openDatabase(databasePath, options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''CREATE TABLE clientas (
          id INTEGER PRIMARY KEY AUTOINCREMENT, nombre TEXT NOT NULL, nombre_normalizado TEXT NOT NULL,
          telefono TEXT, nota TEXT, fecha_registro TEXT NOT NULL, activa INTEGER NOT NULL DEFAULT 1,
          notificar_whatsapp INTEGER NOT NULL DEFAULT 0, eliminada INTEGER NOT NULL DEFAULT 0)''');
        await db.execute('''CREATE TABLE servicios (id INTEGER PRIMARY KEY AUTOINCREMENT, nombre TEXT NOT NULL,
          nombre_normalizado TEXT NOT NULL, precio REAL NOT NULL, activo INTEGER NOT NULL DEFAULT 1)''');
        await db.execute('''CREATE TABLE citas (id INTEGER PRIMARY KEY AUTOINCREMENT, clienta_id INTEGER NOT NULL,
          fecha_hora TEXT NOT NULL, precio_total REAL NOT NULL DEFAULT 0, estado TEXT NOT NULL DEFAULT 'Programada',
          nota TEXT, creada_en TEXT NOT NULL, cerrada_en TEXT, oculto INTEGER NOT NULL DEFAULT 0)''');
        await db.execute('''CREATE TABLE cita_servicios (id INTEGER PRIMARY KEY AUTOINCREMENT, cita_id INTEGER NOT NULL,
          servicio_id INTEGER, nombre_snapshot TEXT NOT NULL, precio_snapshot REAL NOT NULL)''');
        await db.execute('CREATE TABLE configuracion (clave TEXT PRIMARY KEY, valor TEXT NOT NULL)');
        await db.insert('clientas', {'nombre': 'Rosa', 'nombre_normalizado': 'rosa', 'telefono': '+53 5 555-1234', 'fecha_registro': '2025-01-01 10:00:00'});
        await db.insert('configuracion', {'clave': 'nombre_negocio', 'valor': 'Uñas Rosa'});
      },
    ));
    await old.close();

    final clients = await db.getClients();
    expect(clients.single.name, 'Rosa');
    expect(clients.single.countryCode, '+53');
    expect(await db.isPhoneDuplicate('+5355551234'), isTrue, reason: 'telefono_digitos se rellena en la migración');

    final settings = await db.getSettings();
    expect(settings['nombre_negocio'], 'Uñas Rosa', reason: 'los ajustes existentes no se sobrescriben');
    expect(settings['recordatorio_minutos'], '0');

    // Saving used to fail on old databases because codigo_pais / telefono_local did not exist.
    final id = await db.saveClient(nombre: 'Lía', telefono: '+5355550000', codigoPais: '+53', telefonoLocal: '55550000', notificarWhatsappManual: true);
    expect((await db.getClient(id))?.localPhone, '55550000');
    expect((await db.getClient(id))?.smsEnabled, isTrue);
  });

  test('SMS: preferencias independientes, persistentes y activas por defecto con teléfono', () async {
    final id = await db.saveClient(nombre: 'Marta', telefono: '+5355512345');
    var client = await db.getClient(id);
    expect(client?.whatsappEnabled, isTrue);
    expect(client?.smsEnabled, isTrue);

    await db.saveClient(
      id: id,
      nombre: 'Marta',
      telefono: '+5355512345',
      notificarWhatsapp: true,
      notificarWhatsappManual: false,
      notificarSms: false,
      notificarSmsManual: true,
    );
    client = await db.getClient(id);
    expect(client?.whatsappEnabled, isTrue);
    expect(client?.smsEnabled, isFalse);
    expect(client?.smsManuallyDisabled, isTrue);

    await db.saveClient(id: id, nombre: 'Marta', telefono: null);
    client = await db.getClient(id);
    expect(client?.smsEnabled, isFalse);
    await db.saveClient(id: id, nombre: 'Marta', telefono: '+5355512345');
    client = await db.getClient(id);
    expect(client?.smsEnabled, isTrue, reason: 'al agregar teléfono de nuevo ambos canales vuelven al valor predeterminado');
  });

  test('servicio: el borrado real se bloquea con citas y los no usados se pueden borrar', () async {
    final clientId = await db.saveClient(nombre: 'Laura');
    final used = await db.saveService(nombre: 'Gel', precio: 20);
    final unused = await db.saveService(nombre: 'Pedicura', precio: 15);
    await db.saveAppointment(clientId: clientId, dateTime: DateTime(2030, 2, 1, 10), serviceIds: [used], total: 20);

    expect(await db.serviceHasAppointments(used), isTrue);
    expect(await db.serviceHasAppointments(unused), isFalse);

    await db.hideService(unused);
    await db.finalizeServiceDelete(unused);
    expect(await db.getService(unused), isNull);
    await db.hideService(used);
    await db.finalizeServiceDelete(used);
    expect((await db.getService(used))?.active, isFalse);
    expect(await db.serviceHasAppointments(used), isTrue);
  });

  test('teléfono duplicado: compara solo dígitos e ignora la propia ficha', () async {
    final id = await db.saveClient(nombre: 'Ana', telefono: '+53 5555 1234');
    expect(await db.isPhoneDuplicate('+5355551234'), isTrue);
    expect(await db.isPhoneDuplicate('+53 (5555) 1234', excludingId: id), isFalse);
    expect(await db.isPhoneDuplicate('+5300000000'), isFalse);
    expect(await db.isPhoneDuplicate('   '), isFalse);
  });

  test('editar una cita conserva el snapshot de un servicio ya desactivado', () async {
    final clientId = await db.saveClient(nombre: 'Lucía');
    final gel = await db.saveService(nombre: 'Gel', precio: 20);
    final art = await db.saveService(nombre: 'Decoración', precio: 5);
    final id = await db.saveAppointment(clientId: clientId, dateTime: DateTime(2030, 1, 1, 10), serviceIds: [gel, art], total: 25);

    await db.setServiceActive(gel, false);
    await db.saveService(id: art, nombre: 'Decoración premium', precio: 8);
    final other = await db.saveService(nombre: 'Esmaltado', precio: 10);
    await db.setServiceActive(other, false);
    await db.saveAppointment(id: id, clientId: clientId, dateTime: DateTime(2030, 1, 1, 11), serviceIds: [gel, art, other], total: 28);

    final services = await db.getAppointmentServices(id);
    expect(services.map((s) => (s.name, s.price)), [('Gel', 20), ('Decoración premium', 8)],
        reason: 'el inactivo que ya tenía se conserva; uno inactivo nuevo no se añade');
  });

  test('historial paginado: más reciente primero y sin repetir filas', () async {
    final clientId = await db.saveClient(nombre: 'Eva');
    final serviceId = await db.saveService(nombre: 'Manicura', precio: 10);
    final ids = <int>[];
    for (var i = 0; i < 5; i++) {
      final id = await db.saveAppointment(clientId: clientId, dateTime: DateTime(2026, 1, i + 1, 10), serviceIds: [serviceId], total: 10);
      await db.changeAppointmentStatus(id, AppointmentStatus.terminada);
      await db.restoreAppointmentStatus(id, status: AppointmentStatus.terminada, closedAt: DateTime(2026, 1, i + 1, 12));
      ids.add(id);
    }
    await db.saveAppointment(clientId: clientId, dateTime: DateTime(2030, 1, 1), serviceIds: [serviceId], total: 10);

    final first = await db.getClosedAppointments(limit: 3);
    final second = await db.getClosedAppointments(limit: 3, offset: 3);
    expect(first.map((a) => a.id), [ids[4], ids[3], ids[2]]);
    expect(second.map((a) => a.id), [ids[1], ids[0]]);
    expect((await db.getOpenAppointments()).single.status, AppointmentStatus.programada);
  });

  test('solapamiento: detecta citas abiertas a menos de una hora y excluye la propia', () async {
    final clientId = await db.saveClient(nombre: 'Sara');
    final serviceId = await db.saveService(nombre: 'Pedicura', precio: 15);
    final base = DateTime(2030, 5, 10, 15);
    final existing = await db.saveAppointment(clientId: clientId, dateTime: base, serviceIds: [serviceId], total: 15);
    final cancelled = await db.saveAppointment(clientId: clientId, dateTime: base.add(const Duration(minutes: 20)), serviceIds: [serviceId], total: 15);
    await db.changeAppointmentStatus(cancelled, AppointmentStatus.cancelada);

    expect((await db.getOpenAppointmentsNear(base.add(const Duration(minutes: 30)))).map((a) => a.id), [existing]);
    expect(await db.getOpenAppointmentsNear(base.add(const Duration(minutes: 60))), isEmpty);
    expect(await db.getOpenAppointmentsNear(base, excludingId: existing), isEmpty);
  });

  test('resumen semanal: cuenta por SQL sin canceladas ni No asistió', () async {
    final clientId = await db.saveClient(nombre: 'Inés');
    final serviceId = await db.saveService(nombre: 'Uñas', precio: 30);
    final monday = DateTime(2030, 6, 3);
    for (final (day, status) in [(0, null), (2, AppointmentStatus.cancelada), (4, AppointmentStatus.noAsistio), (6, AppointmentStatus.terminada), (7, null)]) {
      final id = await db.saveAppointment(clientId: clientId, dateTime: monday.add(Duration(days: day, hours: 10)), serviceIds: [serviceId], total: 30);
      if (status != null) await db.changeAppointmentStatus(id, status);
    }
    expect(await db.countActiveAppointmentsBetween(monday, monday.add(const Duration(days: 7))), 2);
  });

  test('copia de seguridad: exportar e importar restaura los datos y guarda la base anterior', () async {
    await db.saveSettings({'nombre_negocio': 'Estudio Luna'});
    final clientId = await db.saveClient(nombre: 'Clara');
    final backup = await db.exportBackup();

    await db.saveClient(id: clientId, nombre: 'Clara modificada');
    await db.saveClient(nombre: 'Nueva después de la copia');

    await db.importBackup(backup);
    expect((await db.getClients()).map((c) => c.name), ['Clara']);
    expect((await db.getSettings())['nombre_negocio'], 'Estudio Luna');

    final previous = File(p.join(await getDatabasesPath(), 'manigest_antes_de_importar.db'));
    expect(previous.existsSync(), isTrue);
  });

  test('copia de seguridad: rechaza archivos que no son una base de NailStudio', () async {
    await db.saveClient(nombre: 'Clara');
    await expectLater(db.importBackup(Uint8List.fromList(List.filled(200, 7))), throwsA(isA<BackupImportException>()));

    // A valid SQLite file without the app tables is also rejected.
    final foreignPath = p.join(await getDatabasesPath(), 'ajena.db');
    final foreign = await databaseFactory.openDatabase(foreignPath);
    await foreign.execute('CREATE TABLE notas (id INTEGER)');
    await foreign.close();
    await expectLater(db.importBackup(await File(foreignPath).readAsBytes()), throwsA(isA<BackupImportException>()));

    expect((await db.getClients()).single.name, 'Clara', reason: 'los datos actuales siguen intactos');
  });

  test('eliminar una clienta con historial cancela sus citas programadas y conserva las cerradas', () async {
    final clientId = await db.saveClient(nombre: 'Ana', telefono: '+5355551234');
    final serviceId = await db.saveService(nombre: 'Gel', precio: 20);
    final future = await db.saveAppointment(clientId: clientId, dateTime: DateTime.now().add(const Duration(days: 3)), serviceIds: [serviceId], total: 20);
    final done = await db.saveAppointment(clientId: clientId, dateTime: DateTime.now().add(const Duration(days: 4)), serviceIds: [serviceId], total: 20);
    await db.changeAppointmentStatus(done, AppointmentStatus.terminada);
    expect(await db.countScheduledAppointments(clientId), 1);

    await db.hideClient(clientId);
    await db.finalizeClientDelete(clientId);

    expect(await db.getClient(clientId), isNull);
    final cancelled = await db.getAppointment(future);
    expect(cancelled?.status, AppointmentStatus.cancelada);
    expect(cancelled?.closedAt, isNotNull);
    expect(cancelled?.clientDeleted, isTrue);
    expect((await db.getAppointment(done))?.status, AppointmentStatus.terminada);
    expect(await db.getScheduledAppointmentsAfter(DateTime.now()), isEmpty, reason: 'no quedan recordatorios');
  });
}
