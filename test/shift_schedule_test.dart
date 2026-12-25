import 'package:flutter_test/flutter_test.dart';
import 'package:manigest/utils/date_utils_es.dart';
import 'package:manigest/utils/shift_schedule.dart';

void main() {
  test('parseShiftSchedule ordena, quita duplicados e ignora valores inválidos', () {
    final schedule = parseShiftSchedule('{"1": ["14:30", "09:00", "09:00", "25:00", "x"], "8": ["10:00"], "3": 5}');
    expect(schedule, {1: [540, 870]});
    expect(parseShiftSchedule('no es json'), isEmpty);
    expect(parseShiftSchedule(null), isEmpty);
  });

  test('nearestShift solo asocia horas a 60 minutos o menos', () {
    const shifts = [600, 720]; // 10:00 y 12:00
    expect(nearestShift(620, shifts), 600);
    expect(nearestShift(700, shifts), 720);
    expect(nearestShift(660, shifts), 600, reason: 'empate: se queda con el primero');
    expect(nearestShift(781, shifts), isNull);
  });

  test('reservedShifts marca el turno más cercano de cada cita', () {
    final reserved = reservedShifts([600, 720], [DateTime(2030, 1, 7, 10, 20), DateTime(2030, 1, 7, 15)]);
    expect(reserved, {600});
  });

  group('shiftAvailabilityDays', () {
    test('esta semana va de hoy al domingo', () {
      final days = shiftAvailabilityDays(DateTime(2026, 10, 28, 9), nextWeek: false); // miércoles
      expect(days.map((d) => d.day), [28, 29, 30, 31, 1]);
      expect(days.last.weekday, DateTime.sunday);
    });

    test('la próxima semana va de lunes a domingo', () {
      final days = shiftAvailabilityDays(DateTime(2026, 10, 28, 9), nextWeek: true);
      expect(days.map((d) => (d.month, d.day)), [(11, 2), (11, 3), (11, 4), (11, 5), (11, 6), (11, 7), (11, 8)]);
    });

    test('la semana del cambio de hora no repite ni salta días', () {
      // En las zonas con horario de verano que termina el 1 de noviembre de 2026 (p. ej. America/New_York),
      // sumar 24 h hacía que «Próxima semana» empezara el domingo 1 y perdiera el domingo 8.
      final days = shiftAvailabilityDays(DateTime(2026, 10, 26, 9), nextWeek: false);
      expect(days.length, 7);
      expect(days.map((d) => d.weekday), [1, 2, 3, 4, 5, 6, 7]);
      expect(days.every((d) => d.hour == 0 && d.minute == 0), isTrue);
    });
  });

  test('buildShiftAvailabilityMessage marca reservados y omite turnos de hoy a menos de 6 h', () {
    final now = DateTime(2030, 1, 7, 8); // lunes 8:00
    final message = buildShiftAvailabilityMessage(
      now: now,
      nextWeek: false,
      days: [DateTime(2030, 1, 7), DateTime(2030, 1, 8)],
      schedule: {1: [600, 900], 2: [600]},
      booked: [DateTime(2030, 1, 8, 10, 15)],
      formatTime: formatTime,
    );
    expect(message, 'Turnos disponibles para esta semana:\n○ Lunes:\n3:00 PM\n○ Martes:\n10:00 AM - *Reservado*');
  });
}
