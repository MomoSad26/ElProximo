import 'package:flutter/material.dart';

/// Las seis secciones de la pantalla de monedas.
enum AppSection {
  inicio('Inicio', Icons.home_rounded),
  agenda('Agenda', Icons.calendar_month_rounded),
  citas('Citas', Icons.event_note_rounded),
  clientes('Clientes', Icons.groups_rounded),
  catalogo('Catálogo', Icons.spa_rounded),
  ajustes('Ajustes', Icons.settings_rounded);

  const AppSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Tipos de ventana que puede apilar el [DashboardShell].
enum PanelKind {
  coins,
  section,
  clientDetail,
  clientForm,
  appointmentDetail,
  appointmentHistory,
  appointmentForm,
  serviceForm,
  agendaDay,
  whatsappPreview,
}

/// Una ventana de la pila con sus parámetros.
///
/// [clientId] y [draft] son mutables a propósito: el formulario de cita conserva su borrador
/// cuando se abre el formulario de clienta o el catálogo encima y se recupera al volver.
class PanelRoute {
  PanelRoute(
    this.kind, {
    this.section,
    this.entityId,
    this.clientId,
    this.date,
    this.draft,
    this.reprogram = false,
    this.fromAppointmentForm = false,
    this.resumeWhatsappAppointmentId,
    this.resumeSmsAppointmentId,
    this.messageChannel = 'whatsapp',
    this.message,
    this.phone,
    this.title,
  }) : id = _nextId++;

  static int _nextId = 0;

  final int id;
  final PanelKind kind;
  final AppSection? section;

  /// Id de la clienta, cita o servicio que muestra o edita la ventana.
  final int? entityId;
  int? clientId;
  final DateTime? date;
  Map<String, dynamic>? draft;
  final bool reprogram;

  /// La ventana se abrió desde el formulario de cita (clienta nueva o catálogo) y vuelve a él.
  final bool fromAppointmentForm;
  final int? resumeWhatsappAppointmentId;
  final int? resumeSmsAppointmentId;
  final String messageChannel;
  final String? message;
  final String? phone;
  final String? title;
}
