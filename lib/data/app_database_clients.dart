part of 'app_database.dart';

mixin _Clients {
  Future<Database> get database;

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
    await db.transaction((txn) async {
      // Keep the client row so historical appointments retain their visible name and details.
      await txn.update('clientas', {'eliminada': 2, 'activa': 0, 'notificar_whatsapp': 0, 'notificar_sms': 0},
          where: 'id = ?', whereArgs: [id]);
      // Cancel only still-scheduled appointments so their shifts become available.
      await txn.update('citas', {'estado': AppointmentStatus.cancelada.dbValue, 'cerrada_en': _sqlDate(DateTime.now())},
          where: 'clienta_id = ? AND oculto = 0 AND estado = ?', whereArgs: [id, AppointmentStatus.programada.dbValue]);
    });
  }
}
