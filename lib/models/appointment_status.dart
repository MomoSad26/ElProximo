/// Estados posibles de una cita. [dbValue] es el texto guardado en SQLite.
enum AppointmentStatus {
  programada('Programada', 'Programada'),
  pendienteDeCerrar('Pendiente_de_cerrar', 'Pendiente de cerrar'),
  terminada('Terminada', 'Terminada'),
  cancelada('Cancelada', 'Cancelada'),
  noAsistio('No_asistio', 'No asistió');

  const AppointmentStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  /// Estados que sacan la cita de la agenda activa y la llevan al historial.
  bool get isClosed => this == terminada || this == cancelada || this == noAsistio;

  /// Estados que siguen ocupando un hueco en la agenda.
  bool get isOpen => !isClosed;

  static AppointmentStatus fromDb(String? value) =>
      AppointmentStatus.values.firstWhere((status) => status.dbValue == value, orElse: () => programada);

  static List<String> dbValues(Iterable<AppointmentStatus> statuses) =>
      statuses.map((status) => status.dbValue).toList();
}
