import 'dart:convert';

/// Turnos fijos por día de la semana, guardados en el ajuste `turnos_configurados`
/// como JSON: `{"1": ["09:00", "14:30"], ...}` (1 = lunes … 7 = domingo).
///
/// Los turnos se manejan como minutos desde medianoche, ordenados.
Map<int, List<int>> parseShiftSchedule(String? raw) {
  final schedule = <int, List<int>>{};
  Object? decoded;
  try {
    decoded = jsonDecode(raw ?? '{}');
  } catch (_) {
    return schedule;
  }
  if (decoded is! Map) return schedule;
  for (final entry in decoded.entries) {
    final weekday = int.tryParse('${entry.key}');
    final values = entry.value;
    if (weekday == null || weekday < 1 || weekday > 7 || values is! List) continue;
    final minutes = values.whereType<String>().map(parseShiftTime).whereType<int>().toSet().toList()..sort();
    if (minutes.isNotEmpty) schedule[weekday] = minutes;
  }
  return schedule;
}

/// "HH:mm" → minutos desde medianoche, o null si no es una hora válida.
int? parseShiftTime(String value) {
  final parts = value.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return hour * 60 + minute;
}

/// Margen dentro del cual una hora se asocia al turno más cercano.
const shiftMatchWindowMinutes = 60;

/// Turno más cercano a [minuteOfDay] dentro de [shiftMatchWindowMinutes], o null.
int? nearestShift(int minuteOfDay, Iterable<int> shifts) {
  int? nearest;
  var distance = shiftMatchWindowMinutes + 1;
  for (final shift in shifts) {
    final delta = (minuteOfDay - shift).abs();
    if (delta < distance) {
      nearest = shift;
      distance = delta;
    }
  }
  return nearest;
}

/// Turnos ocupados por citas a las horas [bookedTimes] (cada cita ocupa su turno más cercano).
Set<int> reservedShifts(Iterable<int> shifts, Iterable<DateTime> bookedTimes) => {
      for (final time in bookedTimes) ?nearestShift(time.hour * 60 + time.minute, shifts),
    };

/// Días que cubre «Compartir turnos»: esta semana va de hoy al domingo; la próxima, de lunes a domingo.
///
/// Los días se construyen por calendario (día + 1) y no sumando 24 h, para que el cambio de
/// horario de verano no repita ni salte un día.
List<DateTime> shiftAvailabilityDays(DateTime now, {required bool nextWeek}) {
  final today = DateTime(now.year, now.month, now.day);
  final mondayOffset = today.weekday - DateTime.monday;
  final firstOffset = nextWeek ? 7 - mondayOffset : 0;
  final lastOffset = 13 - mondayOffset - (nextWeek ? 0 : 7);
  return [
    for (var offset = firstOffset; offset <= lastOffset; offset++) DateTime(today.year, today.month, today.day + offset),
  ];
}

const _weekdayNames = {1: 'Lunes', 2: 'Martes', 3: 'Miércoles', 4: 'Jueves', 5: 'Viernes', 6: 'Sábado', 7: 'Domingo'};

/// Texto para WhatsApp con los turnos de [days]. [booked] son las horas de las citas Programadas;
/// los turnos que ocupan se marcan como *Reservado* (negrita en WhatsApp). Los turnos de hoy solo
/// se publican si faltan al menos seis horas.
String buildShiftAvailabilityMessage({
  required DateTime now,
  required bool nextWeek,
  required List<DateTime> days,
  required Map<int, List<int>> schedule,
  required Iterable<DateTime> booked,
  required String Function(DateTime time) formatTime,
}) {
  final lines = <String>[];
  for (final day in days) {
    final shifts = schedule[day.weekday] ?? const <int>[];
    final reserved = reservedShifts(
      shifts,
      booked.where((time) => time.year == day.year && time.month == day.month && time.day == day.day),
    );
    final entries = <String>[];
    for (final shift in shifts) {
      final slot = DateTime(day.year, day.month, day.day, shift ~/ 60, shift % 60);
      final isToday = day.year == now.year && day.month == now.month && day.day == now.day;
      if (isToday && slot.isBefore(now.add(const Duration(hours: 6)))) continue;
      entries.add('${formatTime(slot)}${reserved.contains(shift) ? ' - *Reservado*' : ''}');
    }
    if (entries.isNotEmpty) lines.add('○ ${_weekdayNames[day.weekday]}:\n${entries.join('\n')}');
  }
  final title = nextWeek ? 'Turnos disponibles para la próxima semana:' : 'Turnos disponibles para esta semana:';
  return lines.isEmpty ? '$title\nNo hay turnos configurados disponibles.' : '$title\n${lines.join('\n')}';
}
