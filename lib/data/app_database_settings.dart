part of 'app_database.dart';

mixin _Settings {
  Future<Database> get database;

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
}
