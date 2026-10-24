import 'package:flutter_test/flutter_test.dart';
import 'package:manigest/utils/income_calculator.dart';

void main() {
  final appointments = <Map<String, Object?>>[
    {'estado': 'Terminada', 'cerrada_en': '2026-10-24 09:30:00', 'precio_total': 125.0, 'fecha_hora': '2026-09-01 10:00:00'},
    {'estado': 'Terminada', 'cerrada_en': '2026-10-23 15:00:00', 'precio_total': 80, 'fecha_hora': '2026-10-24 18:00:00'},
    {'estado': 'Terminada', 'cerrada_en': '2026-10-19 08:00:00', 'precio_total': 35.5, 'fecha_hora': '2026-10-02 08:00:00'},
    {'estado': 'Terminada', 'cerrada_en': '2026-10-18 23:59:59', 'precio_total': 500},
    {'estado': 'Cancelada', 'cerrada_en': '2026-10-24 10:00:00', 'precio_total': 999},
    {'estado': 'No_asistio', 'cerrada_en': '2026-10-24 10:00:00', 'precio_total': 999},
    {'estado': 'Pendiente_de_cerrar', 'cerrada_en': null, 'precio_total': 999},
    {'estado': 'Programada', 'cerrada_en': null, 'precio_total': 999},
    {'estado': 'Terminada', 'cerrada_en': null, 'precio_total': 999},
  ];
  final now = DateTime(2026, 10, 24, 13);

  test('Hoy only sums appointments terminated today using their saved total', () {
    expect(calculateIncomeForPeriod(appointments, now: now, period: 'Hoy'), 125);
  });

  test('Semanal uses Monday through Sunday by close timestamp', () {
    expect(calculateIncomeForPeriod(appointments, now: now, period: 'Semanal'), 240.5);
  });

  test('Mensual uses the closure month, including all October terminations', () {
    expect(calculateIncomeForPeriod(appointments, now: now, period: 'Mensual'), 740.5);
  });
}
