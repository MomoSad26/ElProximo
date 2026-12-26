part of 'app_database.dart';

mixin _Services {
  Future<Database> get database;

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
}
