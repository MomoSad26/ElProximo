/// Sums finished appointments using their closure timestamp, never appointment start.
double calculateIncomeForPeriod(
  Iterable<Map<String, Object?>> appointments, {
  required DateTime now,
  required String period,
}) {
  final today = DateTime(now.year, now.month, now.day);
  late final DateTime start;
  late final DateTime end;
  switch (period) {
    case 'Semanal':
      start = today.subtract(Duration(days: today.weekday - DateTime.monday));
      end = start.add(const Duration(days: 7));
      break;
    case 'Mensual':
      start = DateTime(today.year, today.month, 1);
      end = DateTime(today.year, today.month + 1, 1);
      break;
    case 'Hoy':
    default:
      start = today;
      end = today.add(const Duration(days: 1));
      break;
  }

  var total = 0.0;
  for (final appointment in appointments) {
    if (appointment['estado'] != 'Terminada') continue;
    final closedAt = appointment['cerrada_en'];
    if (closedAt is! String || closedAt.trim().isEmpty) continue;
    final closedDate = DateTime.tryParse(closedAt);
    if (closedDate == null || closedDate.isBefore(start) || !closedDate.isBefore(end)) continue;
    final price = appointment['precio_total'];
    if (price is num) total += price.toDouble();
  }
  return total;
}
