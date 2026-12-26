import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/appointment.dart';
import '../models/appointment_status.dart';
import '../models/client.dart';
import '../models/service.dart';
import '../utils/text_normalizer.dart';

part 'app_database_settings.dart';
part 'app_database_clients.dart';
part 'app_database_services.dart';
part 'app_database_appointments.dart';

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

class AppDatabase with _Settings, _Clients, _Services, _Appointments {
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
  @override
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
