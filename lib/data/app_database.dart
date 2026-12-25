import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/appointment.dart';
import '../models/appointment_status.dart';
import '../models/client.dart';
import '../models/service.dart';
import '../utils/text_normalizer.dart';

String _sqlDate(DateTime value) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${value.year}-${two(value.month)}-${two(value.day)} '
      '${two(value.hour)}:${two(value.minute)}:${two(value.second)}';
}

String? _digitsOrNull(String? phone) {
  if (phone == null) return null;
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  return digits.isEmpty ? null : digits;
}

/// Error mostrado a la dueña cuando un archivo de copia no se puede importar.
class BackupImportException implements Exception {
  BackupImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  /// Versión del esquema. Cada subida debe poder migrar desde cualquier versión anterior.
  static const schemaVersion = 4;
  static const fileName = 'manigest.db';
  static const _requiredTables = {'clientas', 'servicios', 'citas', 'cita_servicios', 'configuracion'};
  static const defaultSettings = <String, String>{
    'nombre_negocio': 'Mi negocio de uñas',
    'nombre_duena': 'Dueña',
    'color_acento': '0xFF62DCEB',
    'simbolo_moneda': r'$',
    'recordatorio_minutos': '0',
  };

  Future<Database>? _opening;

  Future<String> databaseFilePath() async => p.join(await getDatabasesPath(), fileName);

  /// Comparte una única apertura aunque varias pantallas consulten a la vez al arrancar.
  Future<Database> get database => _opening ??= _open();

  Future<Database> _open() async {
    try {
      return await openDatabase(
        await databaseFilePath(),
        version: schemaVersion,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) => _ensureSchema(db),
        onUpgrade: (db, oldVersion, newVersion) => _ensureSchema(db),
      );
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  /// Crea lo que falte sin tocar lo existente. Sirve tanto para instalaciones nuevas como para
  /// bases antiguas (o copias importadas) a las que les falten columnas añadidas después.
  static Future<void> _ensureSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS clientas (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        nombre_normalizado TEXT NOT NULL,
        telefono TEXT,
        codigo_pais TEXT NOT NULL DEFAULT '+53',
        telefono_local TEXT,
        telefono_digitos TEXT,
        nota TEXT,
        fecha_registro TEXT NOT NULL,
        activa INTEGER NOT NULL DEFAULT 1,
        notificar_whatsapp INTEGER NOT NULL DEFAULT 0,
        notificar_whatsapp_manual INTEGER NOT NULL DEFAULT 0,
        notificar_sms INTEGER NOT NULL DEFAULT 0,
        notificar_sms_manual INTEGER NOT NULL DEFAULT 0,
        eliminada INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS servicios (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        nombre_normalizado TEXT NOT NULL,
        precio REAL NOT NULL CHECK(precio >= 0),
        activo INTEGER NOT NULL DEFAULT 1,
        eliminado INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS citas (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        clienta_id INTEGER NOT NULL,
        fecha_hora TEXT NOT NULL,
        precio_total REAL NOT NULL DEFAULT 0,
        estado TEXT NOT NULL DEFAULT 'Programada',
        nota TEXT,
        creada_en TEXT NOT NULL,
        cerrada_en TEXT,
        oculto INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY(clienta_id) REFERENCES clientas(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cita_servicios (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cita_id INTEGER NOT NULL,
        servicio_id INTEGER,
        nombre_snapshot TEXT NOT NULL,
        precio_snapshot REAL NOT NULL,
        FOREIGN KEY(cita_id) REFERENCES citas(id) ON DELETE CASCADE,
        FOREIGN KEY(servicio_id) REFERENCES servicios(id) ON DELETE SET NULL
      )
    ''');
    await db.execute('CREATE TABLE IF NOT EXISTS configuracion (clave TEXT PRIMARY KEY, valor TEXT NOT NULL)');

    await _ensureColumns(db, 'clientas', const {
      'nombre_normalizado': "TEXT NOT NULL DEFAULT ''",
      'telefono': 'TEXT',
      'codigo_pais': "TEXT NOT NULL DEFAULT '+53'",
      'telefono_local': 'TEXT',
      'telefono_digitos': 'TEXT',
      'nota': 'TEXT',
      'activa': 'INTEGER NOT NULL DEFAULT 1',
      'notificar_whatsapp': 'INTEGER NOT NULL DEFAULT 0',
      'notificar_whatsapp_manual': 'INTEGER NOT NULL DEFAULT 0',
      'notificar_sms': 'INTEGER NOT NULL DEFAULT 0',
      'notificar_sms_manual': 'INTEGER NOT NULL DEFAULT 0',
      'eliminada': 'INTEGER NOT NULL DEFAULT 0',
    });
    await _ensureColumns(db, 'servicios', const {
      'nombre_normalizado': "TEXT NOT NULL DEFAULT ''",
      'activo': 'INTEGER NOT NULL DEFAULT 1',
      'eliminado': 'INTEGER NOT NULL DEFAULT 0',
    });
    await _ensureColumns(db, 'citas', const {
      'nota': 'TEXT',
      'cerrada_en': 'TEXT',
      'oculto': 'INTEGER NOT NULL DEFAULT 0',
    });

    // Rellena los campos derivados que una base antigua puede no tener.
    final clients = await db.query('clientas', columns: ['id', 'nombre', 'nombre_normalizado', 'telefono', 'telefono_digitos']);
    final batch = db.batch();
    for (final row in clients) {
      final updates = <String, Object?>{};
      final digits = _digitsOrNull(row['telefono'] as String?);
      if (row['telefono_digitos'] != digits) updates['telefono_digitos'] = digits;
      if ((row['nombre_normalizado'] as String? ?? '').isEmpty) {
        updates['nombre_normalizado'] = normalizeSearch(row['nombre'] as String? ?? '');
      }
      if (updates.isNotEmpty) batch.update('clientas', updates, where: 'id = ?', whereArgs: [row['id']]);
    }
    final services = await db.query('servicios', columns: ['id', 'nombre'], where: "nombre_normalizado = ''");
    for (final row in services) {
      batch.update('servicios', {'nombre_normalizado': normalizeSearch(row['nombre'] as String? ?? '')},
          where: 'id = ?', whereArgs: [row['id']]);
    }
    await batch.commit(noResult: true);

    await db.execute('CREATE INDEX IF NOT EXISTS idx_citas_fecha ON citas(fecha_hora)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_citas_estado ON citas(estado)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_citas_cierre ON citas(estado, cerrada_en)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_citas_clienta ON citas(clienta_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_clientas_nombre ON clientas(nombre_normalizado)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_clientas_telefono ON clientas(telefono_digitos)');

    for (final entry in defaultSettings.entries) {
      await db.insert('configuracion', {'clave': entry.key, 'valor': entry.value},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  static Future<void> _ensureColumns(Database db, String table, Map<String, String> columns) async {
    final existing = (await db.rawQuery('PRAGMA table_info($table)')).map((row) => row['name'] as String).toSet();
    for (final entry in columns.entries) {
      if (!existing.contains(entry.key)) {
        await db.execute('ALTER TABLE $table ADD COLUMN ${entry.key} ${entry.value}');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Configuración

  Future<Map<String, String>> getSettings() async {
    final db = await database;
    final rows = await db.query('configuracion');
    return {for (final row in rows) row['clave'] as String: row['valor'] as String};
  }

  Future<void> saveSettings(Map<String, String> values) async {
    final db = await database;
    final batch = db.batch();
    for (final entry in values.entries) {
      batch.insert('configuracion', {'clave': entry.key, 'valor': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------------------------
  // Clientas

  Future<List<Client>> getClients({bool includeInactive = true}) async {
    final db = await database;
    final rows = await db.query(
      'clientas',
      where: 'eliminada = 0${includeInactive ? '' : ' AND activa = 1'}',
      orderBy: 'nombre_normalizado COLLATE NOCASE ASC, nombre COLLATE NOCASE ASC',
    );
    return rows.map(Client.fromRow).toList();
  }

  Future<Client?> getClient(int id) async {
    final db = await database;
    final rows = await db.query('clientas', where: 'id = ? AND eliminada = 0', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Client.fromRow(rows.first);
  }

  Future<int> saveClient({int? id, required String nombre, String? telefono, String codigoPais = '+53', String? telefonoLocal, String? nota,
      bool activa = true, bool notificarWhatsapp = false, bool notificarWhatsappManual = false,
      bool notificarSms = false, bool notificarSmsManual = false}) async {
    final db = await database;
    final phone = (telefono == null || telefono.trim().isEmpty) ? null : telefono.trim();
    final data = <String, Object?>{
      'nombre': nombre.trim(),
      'nombre_normalizado': normalizeSearch(nombre),
      'telefono': phone,
      'telefono_digitos': _digitsOrNull(phone),
      'codigo_pais': codigoPais.trim().isEmpty ? '+53' : codigoPais.trim(),
      'telefono_local': (telefonoLocal == null || telefonoLocal.trim().isEmpty) ? null : telefonoLocal.trim(),
      'nota': (nota == null || nota.trim().isEmpty) ? null : nota.trim(),
      'activa': activa ? 1 : 0,
      'notificar_whatsapp': (phone == null || !notificarWhatsapp) ? 0 : 1,
      'notificar_whatsapp_manual': (phone == null || !notificarWhatsappManual) ? 0 : 1,
      'notificar_sms': (phone == null || !notificarSms) ? 0 : 1,
      'notificar_sms_manual': (phone == null || !notificarSmsManual) ? 0 : 1,
    };
    if (id == null) {
      data['fecha_registro'] = _sqlDate(DateTime.now());
      return db.insert('clientas', data);
    }
    await db.update('clientas', data, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  Future<bool> isPhoneDuplicate(String? phone, {int? excludingId}) async {
    final digits = _digitsOrNull(phone);
    if (digits == null) return false;
    final db = await database;
    final rows = await db.query('clientas',
        columns: ['id'],
        where: 'eliminada = 0 AND telefono_digitos = ?${excludingId == null ? '' : ' AND id != ?'}',
        whereArgs: [digits, ?excludingId],
        limit: 1);
    return rows.isNotEmpty;
  }

  Future<bool> clientHasAppointments(int id) async {
    final db = await database;
    final total = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM citas WHERE clienta_id = ?', [id])) ?? 0;
    return total > 0;
  }

  /// Citas Programadas de una clienta, que se cancelarán si se elimina.
  Future<int> countScheduledAppointments(int clientId) async {
    final db = await database;
    return Sqflite.firstIntValue(await db.rawQuery(
          'SELECT COUNT(*) FROM citas WHERE clienta_id = ? AND oculto = 0 AND estado = ?',
          [clientId, AppointmentStatus.programada.dbValue],
        )) ??
        0;
  }

  Future<void> setClientWhatsAppEnabled(int id, bool enabled) async {
    final db = await database;
    await db.update(
      'clientas',
      {
        'notificar_whatsapp': enabled ? 1 : 0,
        'notificar_whatsapp_manual': 1,
      },
      where: enabled
          ? 'id = ? AND telefono IS NOT NULL AND telefono != ? AND eliminada = 0'
          : 'id = ? AND eliminada = 0',
      whereArgs: enabled ? [id, ''] : [id],
    );
  }

  Future<void> setClientSmsEnabled(int id, bool enabled) async {
    final db = await database;
    await db.update('clientas', {'notificar_sms': enabled ? 1 : 0, 'notificar_sms_manual': 1},
      where: enabled ? 'id = ? AND telefono IS NOT NULL AND telefono != ? AND eliminada = 0' : 'id = ? AND eliminada = 0',
      whereArgs: enabled ? [id, ''] : [id]);
  }

  Future<void> hideClient(int id) async {
    final db = await database;
    await db.update('clientas', {'eliminada': 1}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> restoreClient(int id) async {
    final db = await database;
    await db.update('clientas', {'eliminada': 0}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> finalizeClientDelete(int id) async {
    final db = await database;
    // Preserve the client row whenever a historical appointment still references it.
    final hasHistory = await clientHasAppointments(id);
    if (hasHistory) {
      await db.transaction((txn) async {
        await txn.update('clientas', {'eliminada': 2, 'activa': 0, 'notificar_whatsapp': 0, 'notificar_sms': 0}, where: 'id = ?', whereArgs: [id]);
        // A deleted client cannot be contacted or rebooked: her pending bookings must not keep
        // occupying shifts or firing reminders.
        await txn.update('citas', {'estado': AppointmentStatus.cancelada.dbValue, 'cerrada_en': _sqlDate(DateTime.now())},
            where: 'clienta_id = ? AND oculto = 0 AND estado = ?', whereArgs: [id, AppointmentStatus.programada.dbValue]);
      });
    } else {
      await db.delete('clientas', where: 'id = ? AND eliminada = 1', whereArgs: [id]);
    }
  }

  // ---------------------------------------------------------------------------
  // Catálogo

  Future<List<Service>> getServices({bool activeOnly = false}) async {
    final db = await database;
    final rows = await db.query('servicios',
        where: activeOnly ? 'activo = 1 AND eliminado = 0' : 'eliminado = 0',
        orderBy: 'nombre_normalizado COLLATE NOCASE ASC, nombre COLLATE NOCASE ASC');
    return rows.map(Service.fromRow).toList();
  }

  Future<Service?> getService(int id) async {
    final db = await database;
    final rows = await db.query('servicios', where: 'id = ? AND eliminado = 0', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Service.fromRow(rows.first);
  }

  Future<bool> hasActiveServices() async {
    final db = await database;
    final rows = await db.query('servicios', columns: ['id'], where: 'activo = 1 AND eliminado = 0', limit: 1);
    return rows.isNotEmpty;
  }

  Future<int> saveService({int? id, required String nombre, required double precio, bool? activo}) async {
    final db = await database;
    final data = <String, Object?>{'nombre': nombre.trim(), 'nombre_normalizado': normalizeSearch(nombre), 'precio': precio};
    if (activo != null) data['activo'] = activo ? 1 : 0;
    if (id == null) return db.insert('servicios', data);
    await db.update('servicios', data, where: 'id = ? AND eliminado = 0', whereArgs: [id]);
    return id;
  }

  Future<bool> isServiceNameDuplicate(String nombre, {int? excludingId}) async {
    final db = await database;
    final rows = await db.query('servicios',
      where: 'nombre_normalizado = ?${excludingId == null ? '' : ' AND id != ?'}',
      whereArgs: [normalizeSearch(nombre), ?excludingId], limit: 1);
    return rows.isNotEmpty;
  }

  Future<void> setServiceActive(int id, bool active) async {
    final db = await database;
    await db.update('servicios', {'activo': active ? 1 : 0}, where: 'id = ? AND eliminado = 0', whereArgs: [id]);
  }

  /// Comprueba referencias en citas programadas, pendientes, cerradas e históricas.
  Future<bool> serviceHasAppointments(int id) async {
    final db = await database;
    final count = Sqflite.firstIntValue(await db.rawQuery(
      'SELECT COUNT(*) FROM cita_servicios cs JOIN citas c ON c.id = cs.cita_id WHERE cs.servicio_id = ?', [id])) ?? 0;
    return count > 0;
  }

  Future<void> hideService(int id) async {
    final db = await database;
    await db.update('servicios', {'eliminado': 1}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> restoreService(int id) async {
    final db = await database;
    await db.update('servicios', {'eliminado': 0}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> finalizeServiceDelete(int id) async {
    final db = await database;
    if (await serviceHasAppointments(id)) {
      await db.update('servicios', {'eliminado': 0, 'activo': 0}, where: 'id = ?', whereArgs: [id]);
      return;
    }
    await db.delete('servicios', where: 'id = ? AND eliminado = 1', whereArgs: [id]);
  }

  // ---------------------------------------------------------------------------
  // Citas: lectura

  static final _openStatuses = AppointmentStatus.values.where((status) => status.isOpen).toList();
  static final _closedStatuses = AppointmentStatus.values.where((status) => status.isClosed).toList();

  static String _placeholders(int count) => List.filled(count, '?').join(', ');

  Future<List<Appointment>> _appointmentRows({
    String where = 'a.oculto = 0',
    List<Object?> args = const [],
    String orderBy = 'a.fecha_hora ASC',
    int? limit,
    int? offset,
  }) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT a.*, c.nombre AS clienta_nombre, c.telefono AS clienta_telefono, c.eliminada AS clienta_eliminada,
        GROUP_CONCAT(cs.nombre_snapshot, ' · ') AS servicios_text
      FROM citas a
      JOIN clientas c ON c.id = a.clienta_id
      LEFT JOIN cita_servicios cs ON cs.cita_id = a.id
      WHERE $where
      GROUP BY a.id
      ORDER BY $orderBy
      ${limit == null ? '' : 'LIMIT $limit'}
      ${offset == null ? '' : 'OFFSET $offset'}
    ''', args);
    return rows.map(Appointment.fromRow).toList();
  }

  Future<List<Appointment>> getAppointmentsByClient(int clientId, {int limit = 10}) =>
      _appointmentRows(where: 'a.oculto = 0 AND a.clienta_id = ?', args: [clientId],
          orderBy: 'a.fecha_hora DESC, a.id DESC', limit: limit);

  /// Próxima cita programada de una clienta, para preparar el aviso por WhatsApp.
  Future<Appointment?> getNextScheduledAppointment(int clientId, DateTime after) async {
    final rows = await _appointmentRows(
        where: 'a.oculto = 0 AND a.clienta_id = ? AND a.estado = ? AND a.fecha_hora > ?',
        args: [clientId, AppointmentStatus.programada.dbValue, _sqlDate(after)],
        limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<Appointment?> getAppointment(int id) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT a.*, c.nombre AS clienta_nombre, c.telefono AS clienta_telefono, c.eliminada AS clienta_eliminada
      FROM citas a JOIN clientas c ON c.id = a.clienta_id
      WHERE a.oculto = 0 AND a.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    return Appointment.fromRow(rows.first, services: await getAppointmentServices(id));
  }

  Future<List<AppointmentService>> getAppointmentServices(int appointmentId) async {
    final db = await database;
    final rows = await db.query('cita_servicios', where: 'cita_id = ?', whereArgs: [appointmentId], orderBy: 'id ASC');
    return rows.map(AppointmentService.fromRow).toList();
  }

  /// Citas Programadas y Pendientes de cerrar (las que aún requieren acción).
  Future<List<Appointment>> getOpenAppointments() => _appointmentRows(
        where: 'a.oculto = 0 AND a.estado IN (${_placeholders(_openStatuses.length)})',
        args: AppointmentStatus.dbValues(_openStatuses),
      );

  /// Historial paginado, de la cerrada más reciente a la más antigua.
  Future<List<Appointment>> getClosedAppointments({int limit = 50, int offset = 0}) => _appointmentRows(
        where: 'a.oculto = 0 AND a.estado IN (${_placeholders(_closedStatuses.length)})',
        args: AppointmentStatus.dbValues(_closedStatuses),
        orderBy: 'COALESCE(a.cerrada_en, a.fecha_hora) DESC, a.id DESC',
        limit: limit,
        offset: offset,
      );

  Future<List<Appointment>> getAppointmentsBetween(DateTime start, DateTime end) =>
      _appointmentRows(where: 'a.oculto = 0 AND a.fecha_hora >= ? AND a.fecha_hora < ?',
          args: [_sqlDate(start), _sqlDate(end)]);

  /// Citas Programadas futuras, en orden, para programar recordatorios.
  Future<List<Appointment>> getScheduledAppointmentsAfter(DateTime from, {int limit = 50}) => _appointmentRows(
        where: 'a.oculto = 0 AND a.estado = ? AND a.fecha_hora > ?',
        args: [AppointmentStatus.programada.dbValue, _sqlDate(from)],
        limit: limit,
      );

  /// Citas abiertas a menos de [window] de [dateTime], para avisar de solapamientos.
  Future<List<Appointment>> getOpenAppointmentsNear(DateTime dateTime,
      {Duration window = const Duration(minutes: 60), int? excludingId}) {
    return _appointmentRows(
      where: 'a.oculto = 0 AND a.estado IN (${_placeholders(_openStatuses.length)}) '
          'AND a.fecha_hora > ? AND a.fecha_hora < ?${excludingId == null ? '' : ' AND a.id != ?'}',
      args: [
        ...AppointmentStatus.dbValues(_openStatuses),
        _sqlDate(dateTime.subtract(window)),
        _sqlDate(dateTime.add(window)),
        ?excludingId,
      ],
    );
  }

  /// Cuenta las citas entre [start] y [end] (sin incluir [end]) que no estén canceladas ni marcadas como No asistió.
  Future<int> countActiveAppointmentsBetween(DateTime start, DateTime end) async {
    final db = await database;
    return Sqflite.firstIntValue(await db.rawQuery(
          'SELECT COUNT(*) FROM citas WHERE oculto = 0 AND fecha_hora >= ? AND fecha_hora < ? AND estado NOT IN (?, ?)',
          [_sqlDate(start), _sqlDate(end), AppointmentStatus.cancelada.dbValue, AppointmentStatus.noAsistio.dbValue],
        )) ??
        0;
  }

  /// Suma el total de las citas Terminadas cuya fecha de cierre cae en [start, end).
  Future<double> getIncomeBetween(DateTime start, DateTime end) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(precio_total), 0) AS total FROM citas '
      'WHERE oculto = 0 AND estado = ? AND cerrada_en >= ? AND cerrada_en < ?',
      [AppointmentStatus.terminada.dbValue, _sqlDate(start), _sqlDate(end)],
    );
    return (rows.first['total'] as num).toDouble();
  }

  Future<Map<String, int>> getMonthAppointmentCounts(DateTime month) async {
    final db = await database;
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);
    final rows = await db.rawQuery('''
      SELECT substr(fecha_hora, 1, 10) AS dia, COUNT(*) AS total
      FROM citas
      WHERE oculto = 0 AND estado IN (${_placeholders(_openStatuses.length)})
        AND fecha_hora >= ? AND fecha_hora < ?
      GROUP BY substr(fecha_hora, 1, 10)
    ''', [...AppointmentStatus.dbValues(_openStatuses), _sqlDate(start), _sqlDate(end)]);
    return {for (final row in rows) row['dia'] as String: row['total'] as int};
  }

  // ---------------------------------------------------------------------------
  // Citas: escritura

  Future<int> saveAppointment({int? id, required int clientId, required DateTime dateTime,
      required List<int> serviceIds, required double total, String? nota, bool resetStatus = false}) async {
    if (serviceIds.isEmpty) throw ArgumentError('Selecciona al menos un servicio.');
    final db = await database;
    return db.transaction((txn) async {
      final data = <String, Object?>{
        'clienta_id': clientId,
        'fecha_hora': _sqlDate(dateTime),
        'precio_total': total,
        'nota': (nota == null || nota.trim().isEmpty) ? null : nota.trim(),
      };
      var previousServices = const <Map<String, Object?>>[];
      final int appointmentId;
      if (id == null) {
        data['estado'] = AppointmentStatus.programada.dbValue;
        data['creada_en'] = _sqlDate(DateTime.now());
        appointmentId = await txn.insert('citas', data);
      } else {
        if (resetStatus) {
          data['estado'] = AppointmentStatus.programada.dbValue;
          data['cerrada_en'] = null;
        }
        appointmentId = id;
        previousServices = await txn.query('cita_servicios', where: 'cita_id = ?', whereArgs: [id]);
        await txn.update('citas', data, where: 'id = ?', whereArgs: [id]);
        await txn.delete('cita_servicios', where: 'cita_id = ?', whereArgs: [id]);
      }

      // Active services take the current catalog snapshot; an inactive one is only kept
      // if the appointment already had it, reusing its original snapshot.
      for (final serviceId in serviceIds) {
        final serviceRows = await txn.query('servicios', where: 'id = ? AND activo = 1', whereArgs: [serviceId], limit: 1);
        Map<String, Object?>? snapshot;
        if (serviceRows.isNotEmpty) {
          snapshot = {'nombre_snapshot': serviceRows.first['nombre'], 'precio_snapshot': serviceRows.first['precio']};
        } else {
          for (final previous in previousServices) {
            if (previous['servicio_id'] == serviceId) {
              snapshot = {'nombre_snapshot': previous['nombre_snapshot'], 'precio_snapshot': previous['precio_snapshot']};
              break;
            }
          }
        }
        if (snapshot == null) continue;
        await txn.insert('cita_servicios', {'cita_id': appointmentId, 'servicio_id': serviceId, ...snapshot});
      }

      final count = Sqflite.firstIntValue(await txn.rawQuery('SELECT COUNT(*) FROM cita_servicios WHERE cita_id = ?', [appointmentId])) ?? 0;
      if (count == 0) throw StateError('No se pudo guardar la cita: no hay servicios activos seleccionados.');
      return appointmentId;
    });
  }

  Future<void> consolidateStaleDeletes() async {
    final db = await database;
    // Deletions pending when the process was closed become committed on next launch.
    await db.delete('citas', where: 'oculto = 1');
    final hiddenClients = await db.query('clientas', columns: ['id'], where: 'eliminada = 1');
    for (final client in hiddenClients) {
      await finalizeClientDelete(client['id'] as int);
    }
    final hiddenServices = await db.query('servicios', columns: ['id'], where: 'eliminado = 1');
    for (final service in hiddenServices) {
      await finalizeServiceDelete(service['id'] as int);
    }
  }

  /// Pasa a Pendiente de cerrar las citas cuya hora ya llegó. Devuelve cuántas cambiaron.
  Future<int> transitionOverdueAppointments() async {
    final db = await database;
    return db.update('citas', {'estado': AppointmentStatus.pendienteDeCerrar.dbValue},
      where: 'oculto = 0 AND estado = ? AND fecha_hora <= ?',
      whereArgs: [AppointmentStatus.programada.dbValue, _sqlDate(DateTime.now())]);
  }

  Future<void> changeAppointmentStatus(int id, AppointmentStatus status) async {
    final db = await database;
    await db.update('citas', {
      'estado': status.dbValue,
      'cerrada_en': status.isClosed ? _sqlDate(DateTime.now()) : null,
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> restoreAppointmentStatus(int id, {required AppointmentStatus status, DateTime? closedAt}) async {
    final db = await database;
    await db.update('citas', {'estado': status.dbValue, 'cerrada_en': closedAt == null ? null : _sqlDate(closedAt)},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> hideAppointment(int id) async {
    final db = await database;
    await db.update('citas', {'oculto': 1}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> restoreAppointment(int id) async {
    final db = await database;
    await db.update('citas', {'oculto': 0}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> finalizeAppointmentDelete(int id) async {
    final db = await database;
    await db.delete('citas', where: 'id = ? AND oculto = 1', whereArgs: [id]);
  }

  // ---------------------------------------------------------------------------
  // Copia de seguridad

  /// Devuelve el contenido completo de la base. Cierra la conexión antes de leer para que
  /// todo lo pendiente quede escrito en el archivo; se reabre sola en la siguiente consulta.
  Future<Uint8List> exportBackup() async {
    await close();
    return File(await databaseFilePath()).readAsBytes();
  }

  /// Sustituye todos los datos por los de una copia. Antes guarda la base actual como
  /// `manigest_antes_de_importar.db` en la misma carpeta, por si hay que volver atrás.
  Future<void> importBackup(Uint8List bytes) async {
    const header = 'SQLite format 3';
    if (bytes.length < 100 || String.fromCharCodes(bytes.sublist(0, header.length)) != header) {
      throw BackupImportException('El archivo elegido no es una copia de seguridad de ElPróximo!.');
    }
    final directory = await getDatabasesPath();
    final candidatePath = p.join(directory, 'manigest_importacion.db');
    final candidate = File(candidatePath);
    await candidate.writeAsBytes(bytes, flush: true);
    try {
      final check = await openDatabase(candidatePath, readOnly: true, singleInstance: false);
      try {
        final tables = (await check.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
            .map((row) => row['name'] as String)
            .toSet();
        if (!tables.containsAll(_requiredTables)) {
          throw BackupImportException('El archivo elegido no es una copia de seguridad de ElPróximo!.');
        }
        final version = Sqflite.firstIntValue(await check.rawQuery('PRAGMA user_version')) ?? 0;
        if (version > schemaVersion) {
          throw BackupImportException('La copia se creó con una versión más nueva de la app. Actualiza ElPróximo! antes de importarla.');
        }
      } finally {
        await check.close();
      }
    } on BackupImportException {
      await candidate.delete();
      rethrow;
    } on DatabaseException {
      await candidate.delete();
      throw BackupImportException('El archivo está dañado o no es una copia de seguridad de ElPróximo!.');
    }

    await close();
    final currentPath = await databaseFilePath();
    final current = File(currentPath);
    if (await current.exists()) {
      await current.copy(p.join(directory, 'manigest_antes_de_importar.db'));
    }
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final sidecar = File('$currentPath$suffix');
      if (await sidecar.exists()) await sidecar.delete();
    }
    await candidate.rename(currentPath);
    // Reopening runs the migrations, so an older backup gains any missing columns.
    await database;
    await consolidateStaleDeletes();
  }

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening == null) return;
    try {
      await (await opening).close();
    } catch (_) {
      // A failed open leaves nothing to close.
    }
  }
}
