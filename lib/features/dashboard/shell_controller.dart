import 'package:flutter/material.dart';

import '../../models/appointment_status.dart';
import '../../models/client.dart';
import '../../models/service.dart';
import 'panel_route.dart';

/// Acciones que las pantallas piden al [DashboardShell]: navegación, confirmaciones con
/// Deshacer y mensajes de WhatsApp. Las pantallas solo leen datos; el shell coordina.
abstract interface class ShellController {
  Map<String, String> get settings;
  Color get accent;
  String currency(num amount);

  void push(PanelRoute route);
  void goBack();
  void openSection(AppSection section);
  void openAppointmentForm({int? id, int? clientId, DateTime? date, bool reprogram = false});
  void openAppointmentDetail(int id);
  void openClientDetail(int id);
  void openClientForm({Client? client});
  void openServiceForm({Service? service});

  Future<void> deleteAppointment(int id);
  Future<void> changeAppointmentStatus(int id, AppointmentStatus status);
  Future<void> deleteClient(int id);
  Future<void> deleteService(Service service);
  Future<void> deactivateService(Service service);
  Future<void> reactivateService(Service service);
  Future<bool> changeServiceActive(Service service, bool previousValue, bool active);

  Future<void> prepareAppointmentMessage(int id, {bool askToAddPhone = true});
  Future<void> prepareAppointmentSmsMessage(int id, {bool askToAddPhone = true});
  Future<void> prepareClientMessage(int clientId);
  Future<void> prepareClientSmsMessage(int clientId);
  Future<void> prepareCatalogMessage({bool openWhatsApp = false});
  Future<void> prepareShiftAvailability({required bool nextWeek});
  Future<void> callPhone(String phone);

  /// Vuelve a leer ajustes y avisa a todas las pantallas de que los datos cambiaron.
  Future<void> refresh();

  /// Tras importar una copia: descarta los Deshacer pendientes y recarga todo.
  Future<void> onDataReplaced();
}
