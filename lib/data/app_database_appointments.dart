part of 'app_database.dart';

mixin _Appointments {
  Future<Database> get database;
  Future<void> finalizeClientDelete(int id);
  Future<void> finalizeServiceDelete(int id);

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
}
