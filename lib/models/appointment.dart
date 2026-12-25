import 'appointment_status.dart';

/// Servicio guardado dentro de una cita con nombre y precio congelados (snapshot).
class AppointmentService {
  const AppointmentService({required this.serviceId, required this.name, required this.price});

  factory AppointmentService.fromRow(Map<String, Object?> row) => AppointmentService(
        serviceId: row['servicio_id'] as int?,
        name: row['nombre_snapshot'] as String,
        price: (row['precio_snapshot'] as num).toDouble(),
      );

  final int? serviceId;
  final String name;
  final double price;
}

/// Cita con los datos de la clienta necesarios para listarla.
class Appointment {
  const Appointment({
    required this.id,
    required this.clientId,
    required this.dateTime,
    required this.total,
    required this.status,
    required this.clientName,
    this.clientPhone,
    this.clientDeleted = false,
    this.note,
    this.closedAt,
    this.servicesText,
    this.services = const [],
  });

  factory Appointment.fromRow(Map<String, Object?> row, {List<AppointmentService> services = const []}) {
    final closedAt = row['cerrada_en'] as String?;
    return Appointment(
      id: row['id'] as int,
      clientId: row['clienta_id'] as int,
      dateTime: DateTime.parse(row['fecha_hora'] as String),
      total: (row['precio_total'] as num).toDouble(),
      status: AppointmentStatus.fromDb(row['estado'] as String?),
      note: row['nota'] as String?,
      closedAt: closedAt == null ? null : DateTime.parse(closedAt),
      clientName: row['clienta_nombre'] as String? ?? 'Clienta',
      clientPhone: row['clienta_telefono'] as String?,
      clientDeleted: (row['clienta_eliminada'] as int? ?? 0) == 2,
      servicesText: row['servicios_text'] as String?,
      services: services,
    );
  }

  final int id;
  final int clientId;
  final DateTime dateTime;
  final double total;
  final AppointmentStatus status;
  final String? note;
  final DateTime? closedAt;
  final String clientName;
  final String? clientPhone;
  final bool clientDeleted;
  final String? servicesText;
  final List<AppointmentService> services;
}
