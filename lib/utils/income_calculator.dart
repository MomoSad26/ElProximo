/// Periodos del bloque Ingresos de Inicio.
enum IncomePeriod {
  hoy('Hoy'),
  semanal('Semanal'),
  mensual('Mensual');

  const IncomePeriod(this.label);
  final String label;

  /// Rango [start, end) del periodo que contiene [now]. La semana va de lunes a domingo.
  (DateTime, DateTime) boundsFor(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    switch (this) {
      case IncomePeriod.semanal:
        final start = today.subtract(Duration(days: today.weekday - DateTime.monday));
        return (start, DateTime(start.year, start.month, start.day + 7));
      case IncomePeriod.mensual:
        return (DateTime(today.year, today.month, 1), DateTime(today.year, today.month + 1, 1));
      case IncomePeriod.hoy:
        return (today, DateTime(today.year, today.month, today.day + 1));
    }
  }
}
