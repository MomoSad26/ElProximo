/// Ficha de clienta tal como se guarda en la tabla `clientas`.
class Client {
  const Client({
    required this.id,
    required this.name,
    required this.registeredAt,
    this.phone,
    this.countryCode = '+53',
    this.localPhone,
    this.note,
    this.active = true,
    this.notifyWhatsapp = false,
    this.notifyWhatsappManual = false,
    this.notifySms = false,
    this.notifySmsManual = false,
  });

  factory Client.fromRow(Map<String, Object?> row) => Client(
        id: row['id'] as int,
        name: row['nombre'] as String,
        phone: row['telefono'] as String?,
        countryCode: row['codigo_pais'] as String? ?? '+53',
        localPhone: row['telefono_local'] as String?,
        note: row['nota'] as String?,
        registeredAt: DateTime.parse(row['fecha_registro'] as String),
        active: (row['activa'] as int? ?? 1) == 1,
        notifyWhatsapp: (row['notificar_whatsapp'] as int? ?? 0) == 1,
        notifyWhatsappManual: (row['notificar_whatsapp_manual'] as int? ?? 0) == 1,
        notifySms: (row['notificar_sms'] as int? ?? 0) == 1,
        notifySmsManual: (row['notificar_sms_manual'] as int? ?? 0) == 1,
      );

  final int id;
  final String name;
  final String? phone;
  final String countryCode;
  final String? localPhone;
  final String? note;
  final DateTime registeredAt;
  final bool active;
  final bool notifyWhatsapp;
  final bool notifyWhatsappManual;
  final bool notifySms;
  final bool notifySmsManual;

  bool get hasPhone => phone?.trim().isNotEmpty == true;

  /// WhatsApp queda activado por defecto al tener teléfono, salvo que la dueña lo desactivara a mano.
  bool get whatsappEnabled => hasPhone && (!notifyWhatsappManual || notifyWhatsapp);

  /// WhatsApp fue desactivado explícitamente por la dueña.
  bool get whatsappManuallyDisabled => notifyWhatsappManual && !notifyWhatsapp;
  bool get smsEnabled => hasPhone && (!notifySmsManual || notifySms);
  bool get smsManuallyDisabled => notifySmsManual && !notifySms;

  String get initial => name.trim().isEmpty ? '?' : name.trim().substring(0, 1).toUpperCase();

  String get displayName => active ? name : '$name · Inactiva';
}
