import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/app_database.dart';
import '../../models/appointment_status.dart';
import '../../models/client.dart';
import '../../models/service.dart';
import '../../services/reminder_service.dart';
import '../../services/whatsapp_service.dart';
import '../../utils/date_utils_es.dart';
import '../agenda/agenda_day_page.dart';
import '../agenda/agenda_page.dart';
import '../appointments/appointment_detail_page.dart';
import '../appointments/appointment_form_page.dart';
import '../appointments/appointment_history_page.dart';
import '../appointments/appointments_page.dart';
import '../catalog/catalog_page.dart';
import '../catalog/service_form_page.dart';
import '../clients/client_detail_page.dart';
import '../clients/client_form_page.dart';
import '../clients/clients_page.dart';
import '../home/home_page.dart';
import '../messages/message_preview_page.dart';
import '../settings/settings_page.dart';
import 'coins_home.dart';
import 'panel_route.dart';
import 'shell_controller.dart';

class _PendingUndo {
  _PendingUndo({
    required this.id,
    required this.label,
    required this.restore,
    required this.finalize,
  });
  final int id;
  final String label;
  final Future<void> Function() restore;
  final Future<void> Function() finalize;
  Timer? timer;
}

/// Contenedor de la app: pila de ventanas animadas, avisos de Deshacer y acciones compartidas.
class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key, this.enableOverdueTimer = true});
  final bool enableOverdueTimer;
  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> implements ShellController {
  final AppDatabase _db = AppDatabase.instance;
  final List<PanelRoute> _stack = [];
  PanelRoute _route = PanelRoute(PanelKind.section, section: AppSection.inicio);
  PanelRoute? _outgoingRoute;
  Timer? _outgoingTimer;
  Map<String, String> _settings = {};
  bool _loading = true;
  Timer? _transitionTimer;
  final Map<int, _PendingUndo> _pendingUndos = {};
  int _nextUndoId = 0;
  bool _edgeSwipeActive = false;
  double _edgeSwipeDistance = 0;

  /// Sube cada vez que cambian los datos; las pantallas solo vuelven a consultar SQLite entonces.
  int _dataVersion = 0;

  @override
  Map<String, String> get settings => _settings;

  @override
  Color get accent {
    final raw = _settings['color_acento'] ?? '0xFF62DCEB';
    final parsed = int.tryParse(raw.replaceFirst('0x', ''), radix: 16);
    return Color(parsed ?? 0xFF62DCEB);
  }

  @override
  void initState() {
    super.initState();
    _initialize();
    if (widget.enableOverdueTimer) {
      _transitionTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
        // Only redraw when an appointment actually moved to Pendiente de cerrar.
        final changed = await _db.transitionOverdueAppointments();
        if (changed > 0 && mounted) setState(() => _dataVersion++);
      });
    }
  }

  Future<void> _initialize() async {
    await _db.consolidateStaleDeletes();
    await _db.transitionOverdueAppointments();
    final settings = await _db.getSettings();
    // Replace the former built-in rose accent but preserve any color the owner chose.
    if (settings['color_acento'] == '0xFFB76E79') {
      settings['color_acento'] = '0xFF62DCEB';
      await _db.saveSettings({'color_acento': '0xFF62DCEB'});
    }
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _loading = false;
    });
    unawaited(_syncReminders());
  }

  @override
  Future<void> refresh() async {
    await _db.transitionOverdueAppointments();
    final settings = await _db.getSettings();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _dataVersion++;
    });
    unawaited(_syncReminders());
  }

  @override
  Future<void> onDataReplaced() async {
    // Pending undos point at rows of the previous database; they must not run on the new one.
    for (final pending in _pendingUndos.values) {
      pending.timer?.cancel();
    }
    _pendingUndos.clear();
    await refresh();
  }

  Future<void> _syncReminders() async {
    if (!ReminderService.instance.isSupported) return;
    try {
      final minutes = int.tryParse(_settings['recordatorio_minutos'] ?? '') ?? 0;
      final upcoming = minutes <= 0 ? const <Never>[] : await _db.getScheduledAppointmentsAfter(DateTime.now());
      await ReminderService.instance.sync(upcoming, minutesBefore: minutes);
    } catch (error) {
      debugPrint('No se pudieron actualizar los recordatorios: $error');
    }
  }

  @override
  void dispose() {
    _transitionTimer?.cancel();
    for (final pending in _pendingUndos.values) {
      pending.timer?.cancel();
    }
    _outgoingTimer?.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Deshacer

  Future<void> _scheduleUndo({
    required String label,
    required Future<void> Function() restore,
    required Future<void> Function() finalize,
  }) {
    final pending = _PendingUndo(
      id: ++_nextUndoId,
      label: label,
      restore: restore,
      finalize: finalize,
    );
    if (!mounted) return pending.finalize();
    _pendingUndos[pending.id] = pending;
    setState(() {});
    pending.timer = Timer(const Duration(seconds: 5), () async {
      final active = _pendingUndos.remove(pending.id);
      if (active == null) return;
      if (mounted) setState(() {});
      await active.finalize();
      if (mounted) await refresh();
    });
    return Future<void>.value();
  }

  Future<void> _undoPending(int id) async {
    final pending = _pendingUndos.remove(id);
    if (pending == null) return;
    pending.timer?.cancel();
    if (mounted) setState(() {});
    try {
      await pending.restore();
    } catch (error) {
      _showMessage('No se pudo deshacer la acción: $error');
    } finally {
      if (mounted) await refresh();
    }
  }

  // ---------------------------------------------------------------------------
  // Navegación

  @override
  void push(PanelRoute route) {
    _outgoingTimer?.cancel();
    setState(() {
      _outgoingRoute = null;
      _stack.add(_route);
      _route = route;
    });
  }

  @override
  void goBack() {
    if (_stack.isEmpty) return;
    _outgoingTimer?.cancel();
    final leaving = _route;
    final previous = _stack.removeLast();
    setState(() {
      _route = previous;
      _outgoingRoute = leaving;
    });
    _outgoingTimer = Timer(const Duration(milliseconds: 260), () {
      if (!mounted || _outgoingRoute?.id != leaving.id) return;
      setState(() => _outgoingRoute = null);
    });
  }

  @override
  void openSection(AppSection section) {
    if (_route.kind == PanelKind.section && _route.section == section && !_route.fromAppointmentForm) return;
    _outgoingTimer?.cancel();
    setState(() {
      _stack.clear();
      _outgoingRoute = null;
      _route = PanelRoute(PanelKind.section, section: section);
    });
  }

  @override
  void openAppointmentForm({int? id, int? clientId, DateTime? date, bool reprogram = false}) =>
      push(PanelRoute(PanelKind.appointmentForm, entityId: id, clientId: clientId, date: date, reprogram: reprogram));

  @override
  void openAppointmentDetail(int id) => push(PanelRoute(PanelKind.appointmentDetail, entityId: id));

  @override
  void openClientDetail(int id) => push(PanelRoute(PanelKind.clientDetail, entityId: id));

  @override
  void openClientForm({Client? client}) => push(PanelRoute(PanelKind.clientForm, entityId: client?.id));

  @override
  void openServiceForm({Service? service}) => push(PanelRoute(PanelKind.serviceForm, entityId: service?.id));

  void _openCatalogPreservingForm(PanelRoute formRoute, Map<String, dynamic> draft) {
    formRoute.draft = draft;
    push(PanelRoute(PanelKind.section, section: AppSection.catalogo, fromAppointmentForm: true));
  }

  // ---------------------------------------------------------------------------
  // Diálogos y acciones con Deshacer

  Future<bool> _confirm({required String title, required String message, String yesText = 'Aceptar', String noText = 'Cancelar'}) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(noText)),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(yesText)),
        ],
      ),
    );
    return result == true;
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Future<void> deleteAppointment(int id) async {
    final yes = await _confirm(title: 'Eliminar cita', message: '¿Deseas eliminar esta cita? Podrás deshacerlo durante 5 segundos.');
    if (!yes) return;
    await _db.hideAppointment(id);
    await _scheduleUndo(
      label: 'Cita eliminada',
      restore: () => _db.restoreAppointment(id),
      finalize: () => _db.finalizeAppointmentDelete(id),
    );
    await refresh();
    if (_route.kind == PanelKind.appointmentDetail) goBack();
  }

  @override
  Future<void> changeAppointmentStatus(int id, AppointmentStatus status) async {
    final appointment = await _db.getAppointment(id);
    if (appointment == null) return;
    final (action, message, label) = switch (status) {
      AppointmentStatus.cancelada => ('Cancelar cita', '¿Deseas cancelar esta cita?', 'Cita cancelada'),
      AppointmentStatus.noAsistio => ('Marcar cita como No asistió', '¿Confirmas que la clienta no asistió?', 'Cita marcada como No asistió'),
      AppointmentStatus.terminada => ('Terminar cita', '¿Deseas marcar la cita como terminada?', 'Cita terminada'),
      _ => ('Actualizar cita', '¿Deseas actualizar el estado de esta cita?', 'Cita actualizada'),
    };
    final confirmed = await _confirm(title: action, message: '$message Podrás deshacerlo durante 5 segundos.');
    if (!confirmed) return;
    await _db.changeAppointmentStatus(id, status);
    await _scheduleUndo(
      label: label,
      restore: () => _db.restoreAppointmentStatus(id, status: appointment.status, closedAt: appointment.closedAt),
      finalize: () async {},
    );
    await refresh();
  }

  @override
  Future<void> deleteClient(int id) async {
    final client = await _db.getClient(id);
    if (client == null) return;
    final hasHistory = await _db.clientHasAppointments(id);
    final yes = hasHistory
        ? await _confirm(
            title: 'Eliminar clienta',
            message: '${client.name} tiene citas registradas. Se eliminará de la lista y no se podrá reactivar; '
                'sus citas permanecerán en el historial con el nombre en gris.',
            yesText: 'Eliminar',
          )
        : await _confirm(title: 'Eliminar clienta', message: '¿Deseas eliminar a ${client.name}? Podrás deshacerlo durante 5 segundos.', yesText: 'Eliminar');
    if (!yes) return;
    await _db.hideClient(id);
    await _scheduleUndo(
      label: 'Clienta eliminada',
      restore: () => _db.restoreClient(id),
      finalize: () => _db.finalizeClientDelete(id),
    );
    await refresh();
    if (_route.kind == PanelKind.clientDetail) goBack();
  }

  @override
  Future<void> deleteService(Service service) async {
    final used = await _db.serviceHasAppointments(service.id);
    if (used) {
      if (!service.active) {
        _showMessage('Este servicio está usado en citas y ya está en Inactivos. No se puede eliminar.');
        return;
      }
      final move = await _confirm(
        title: 'No se puede eliminar el servicio',
        message: 'Este servicio está usado en citas. No se puede eliminar. Puedes moverlo a Inactivos para que no aparezca en nuevas citas.',
        noText: 'Cancelar',
        yesText: 'Mover a Inactivos',
      );
      if (!move) return;
      await _db.setServiceActive(service.id, false);
      await _scheduleUndo(
        label: 'Servicio movido a Inactivos',
        restore: () => _db.setServiceActive(service.id, true),
        finalize: () async {},
      );
      await refresh();
      return;
    }
    final yes = await _confirm(
      title: 'Eliminar servicio',
      message: '¿Deseas eliminar definitivamente “${service.name}”? Podrás deshacerlo durante 5 segundos.',
      yesText: 'Aceptar',
      noText: 'Cancelar',
    );
    if (!yes) return;
    await _db.hideService(service.id);
    await _scheduleUndo(
      label: 'Servicio eliminado',
      restore: () => _db.restoreService(service.id),
      finalize: () => _db.finalizeServiceDelete(service.id),
    );
    await refresh();
  }

  @override
  Future<void> deactivateService(Service service) async {
    await changeServiceActive(service, service.active, false);
  }

  @override
  Future<void> reactivateService(Service service) async {
    await changeServiceActive(service, service.active, true);
  }

  @override
  Future<bool> changeServiceActive(Service service, bool previousValue, bool active) async {
    if (previousValue == active) return true;
    final confirmed = await _confirm(
      title: active ? 'Reactivar servicio' : 'Mover a Inactivos',
      message: active
          ? '¿Deseas reactivar “${service.name}”? Volverá a aparecer al crear nuevas citas. Podrás deshacerlo durante 5 segundos.'
          : '¿Deseas mover “${service.name}” a Inactivos? No aparecerá al crear nuevas citas. Podrás deshacerlo durante 5 segundos.',
      yesText: active ? 'Reactivar' : 'Aceptar',
      noText: 'Cancelar',
    );
    if (!confirmed) return false;
    await _db.setServiceActive(service.id, active);
    await _scheduleUndo(
      label: active ? 'Servicio reactivado' : 'Servicio movido a Inactivos',
      restore: () => _db.setServiceActive(service.id, previousValue),
      finalize: () async {},
    );
    await refresh();
    return true;
  }

  // ---------------------------------------------------------------------------
  // WhatsApp y teléfono

  @override
  Future<void> callPhone(String phone) async {
    if (phone.trim().isEmpty) return;
    final launched = await WhatsAppService.callPhone(phone);
    if (!launched) _showMessage('No se pudo abrir el marcador del teléfono.');
  }

  @override
  Future<void> prepareAppointmentMessage(int id, {bool askToAddPhone = true}) =>
      _prepareAppointmentMessage(id, channel: 'whatsapp', askToAddPhone: askToAddPhone);

  @override
  Future<void> prepareAppointmentSmsMessage(int id, {bool askToAddPhone = true}) =>
      _prepareAppointmentMessage(id, channel: 'sms', askToAddPhone: askToAddPhone);

  Future<void> _prepareAppointmentMessage(int id, {required String channel, bool askToAddPhone = true}) async {
    final appointment = await _db.getAppointment(id);
    if (appointment == null) return;
    final client = await _db.getClient(appointment.clientId);
    if (client == null) return;
    final phone = client.phone?.trim() ?? '';
    if (phone.isEmpty) {
      if (!askToAddPhone) {
        _showMessage('Añade un número de contacto para preparar el mensaje.');
        return;
      }
      final addPhone = await _confirm(
        title: 'Falta el número de contacto',
        message: 'Esta clienta no tiene teléfono. ¿Deseas agregar número de contacto?',
        yesText: 'Sí',
        noText: 'No',
      );
      if (addPhone) {
        push(PanelRoute(
          PanelKind.clientForm,
          entityId: client.id,
          resumeWhatsappAppointmentId: channel == 'whatsapp' ? id : null,
          resumeSmsAppointmentId: channel == 'sms' ? id : null,
        ));
      }
      return;
    }

    final enabled = channel == 'sms' ? client.smsEnabled : client.whatsappEnabled;
    final manuallyDisabled = channel == 'sms' ? client.smsManuallyDisabled : client.whatsappManuallyDisabled;
    if (!enabled && manuallyDisabled) {
      final channelName = channel == 'sms' ? 'SMS' : 'WhatsApp';
      final enableNotifications = await _confirm(
        title: 'Notificaciones desactivadas',
        message: 'La notificación por $channelName está desactivada para esta clienta. ¿Deseas activarla?',
        yesText: 'Activar',
        noText: 'No, gracias',
      );
      if (!enableNotifications) return;
      if (channel == 'sms') {
        await _db.setClientSmsEnabled(client.id, true);
      } else {
        await _db.setClientWhatsAppEnabled(client.id, true);
      }
      await refresh();
    }
    final date = appointment.dateTime;
    final message = 'Hola ${client.name}, recuerde que ${relativeAppointmentDate(date, DateTime.now())} tiene cita conmigo a las ${formatTime(date)}. Por favor, si se le presenta algún problema me avisa con antelación. Gracias.';
    push(PanelRoute(
      PanelKind.whatsappPreview,
      message: message,
      phone: phone,
      title: channel == 'sms' ? 'Notificación por SMS' : 'Notificación de cita',
      messageChannel: channel,
    ));
  }

  @override
  Future<void> prepareClientMessage(int clientId) async {
    final upcoming = await _db.getNextScheduledAppointment(clientId, DateTime.now());
    if (upcoming == null) {
      _showMessage('Esta clienta no tiene una cita futura programada. Agenda una cita primero.');
      return;
    }
    await prepareAppointmentMessage(upcoming.id);
  }

  @override
  Future<void> prepareClientSmsMessage(int clientId) async {
    final upcoming = await _db.getNextScheduledAppointment(clientId, DateTime.now());
    if (upcoming == null) {
      _showMessage('Esta clienta no tiene una cita futura programada. Agenda una cita primero.');
      return;
    }
    await prepareAppointmentSmsMessage(upcoming.id);
  }

  @override
  Future<void> prepareCatalogMessage({bool openWhatsApp = false}) async {
    final services = await _db.getServices(activeOnly: true);
    if (services.isEmpty) {
      _showMessage('Agrega al menos un servicio activo para compartir el catálogo.');
      return;
    }
    final lines = services.map((service) => '• ${service.name} – ${currency(service.price)}').join('\n');
    final businessName = _settings['nombre_negocio'] ?? 'Mi negocio de uñas';
    final message = 'Catálogo de servicios – $businessName\n\n$lines';
    if (openWhatsApp) {
      final opened = await WhatsAppService.openMessage(phone: null, message: message);
      if (!opened) _showMessage('No se pudo abrir WhatsApp. Comprueba que esté instalado o usa WhatsApp Web.');
      return;
    }
    push(PanelRoute(PanelKind.whatsappPreview, message: message, title: 'Catálogo de servicios'));
  }

  @override
  Future<void> prepareShiftAvailability({required bool nextWeek}) async {
    final Map<String, dynamic> shifts;
    try { shifts = jsonDecode(_settings['turnos_configurados'] ?? '{}') as Map<String, dynamic>; } catch (_) { shifts = {}; }
    final today = DateTime.now();
    final monday = DateTime(today.year, today.month, today.day).subtract(Duration(days: today.weekday - 1));
    final start = nextWeek ? monday.add(const Duration(days: 7)) : DateTime(today.year, today.month, today.day);
    final end = nextWeek ? start.add(const Duration(days: 7)) : monday.add(const Duration(days: 7));
    final appointments = await _db.getAppointmentsBetween(start, end);
    const days = {1: 'Lunes', 2: 'Martes', 3: 'Miércoles', 4: 'Jueves', 5: 'Viernes', 6: 'Sábado', 7: 'Domingo'};
    final lines = <String>[];
    for (var day = start; day.isBefore(end); day = day.add(const Duration(days: 1))) {
      final raw = (shifts[day.weekday.toString()] as List?)?.whereType<String>().toList() ?? const <String>[];
      final entries = <String>[];
      final reservedMinutes = <int>{};
      final dayAppointments = appointments.where((a) => a.status == AppointmentStatus.programada && DateUtils.isSameDay(a.dateTime, day)).toList();
      for (final appointment in dayAppointments) {
        final minute = appointment.dateTime.hour * 60 + appointment.dateTime.minute;
        int? nearest; var distance = 61;
        for (final value in raw) { final parts = value.split(':'); if (parts.length != 2) continue; final slotMinute = int.parse(parts[0]) * 60 + int.parse(parts[1]); final delta = (minute - slotMinute).abs(); if (delta < distance && delta <= 60) { nearest = slotMinute; distance = delta; } }
        if (nearest != null) reservedMinutes.add(nearest);
      }
      for (final value in raw) {
        final parts = value.split(':'); if (parts.length != 2) continue;
        final hour = int.tryParse(parts[0]); final minute = int.tryParse(parts[1]); if (hour == null || minute == null) continue;
        final slot = DateTime(day.year, day.month, day.day, hour, minute);
        if (!nextWeek && DateUtils.isSameDay(day, today) && slot.isBefore(today.add(const Duration(hours: 6)))) continue;
        final reserved = reservedMinutes.contains(hour * 60 + minute);
        entries.add('${formatTime(slot)}${reserved ? ' - *Reservado*' : ''}');
      }
      if (entries.isNotEmpty) lines.add('○ ${days[day.weekday]}:\n${entries.join('\n')}');
    }
    final title = nextWeek ? 'Turnos disponibles para la próxima semana:' : 'Turnos disponibles para esta semana:';
    final message = lines.isEmpty ? '$title\nNo hay turnos configurados disponibles.' : '$title\n${lines.join('\n')}';
    push(PanelRoute(PanelKind.whatsappPreview, message: message, title: nextWeek ? 'Turnos · Próxima semana' : 'Turnos · Esta semana'));
  }

  @override
  String currency(num amount) {
    final symbol = _settings['simbolo_moneda'] ?? r'$';
    return '$symbol${amount.toStringAsFixed(amount.truncateToDouble() == amount ? 0 : 2)}';
  }

  // ---------------------------------------------------------------------------
  // Construcción de ventanas

  Widget _sectionPage(PanelRoute route) {
    final version = _dataVersion;
    final Widget content = switch (route.section!) {
      AppSection.inicio => HomePage(db: _db, controller: this, dataVersion: version),
      AppSection.agenda => AgendaPage(db: _db, controller: this, dataVersion: version),
      AppSection.citas => AppointmentsPage(db: _db, controller: this, dataVersion: version),
      AppSection.clientes => ClientsPage(db: _db, controller: this, dataVersion: version),
      AppSection.catalogo => CatalogPage(db: _db, controller: this, dataVersion: version, fromAppointmentForm: route.fromAppointmentForm),
      AppSection.ajustes => SettingsPage(
          key: const ValueKey('settings-page'),
          db: _db,
          initialSettings: _settings,
          onSaved: () async {
            await refresh();
            _showMessage('Ajustes guardados');
          },
          onDataReplaced: onDataReplaced,
        ),
    };
    // Las secciones principales viven bajo la barra de navegación; los subflujos
    // conservan su botón Volver propio.
    if (route.fromAppointmentForm) return content;
    return content;
  }

  Widget _renderPanelFor(PanelRoute route) {
    final version = _dataVersion;
    switch (route.kind) {
      case PanelKind.coins:
        return CoinsHome(businessName: _settings['nombre_negocio'] ?? 'Mi negocio de uñas', onOpen: openSection);
      case PanelKind.section:
        return _sectionPage(route);
      case PanelKind.clientDetail:
        return ClientDetailPage(db: _db, controller: this, dataVersion: version, clientId: route.entityId!);
      case PanelKind.clientForm:
        return ClientFormPage(
          db: _db,
          key: ValueKey('client-form-${route.id}'),
          clientId: route.entityId,
          onBack: goBack,
          onSave: (id) async {
            await refresh();
            if (route.fromAppointmentForm && _stack.isNotEmpty && _stack.last.kind == PanelKind.appointmentForm) {
              final formRoute = _stack.last;
              formRoute.clientId = id;
              formRoute.draft = {...?formRoute.draft, 'clientId': id};
            }
            goBack();
            final resumeId = route.resumeWhatsappAppointmentId;
            if (resumeId != null) await prepareAppointmentMessage(resumeId, askToAddPhone: false);
            final resumeSmsId = route.resumeSmsAppointmentId;
            if (resumeSmsId != null) await prepareAppointmentSmsMessage(resumeSmsId, askToAddPhone: false);
          },
        );
      case PanelKind.appointmentDetail:
        return AppointmentDetailPage(db: _db, controller: this, dataVersion: version, appointmentId: route.entityId!);
      case PanelKind.appointmentHistory:
        return AppointmentHistoryPage(db: _db, controller: this, dataVersion: version);
      case PanelKind.appointmentForm:
        return AppointmentFormPage(
          // A new client chosen from the nested form changes clientId, rebuilding the form from its draft.
          key: ValueKey('appointment-form-${route.id}-${route.clientId ?? ''}'),
          db: _db,
          dataVersion: version,
          initialId: route.entityId,
          initialClientId: route.clientId,
          initialDate: route.date,
          initialDraft: route.draft,
          resetStatusOnSave: route.reprogram,
          onBack: goBack,
          currency: currency,
          onOpenCatalog: (draft) => _openCatalogPreservingForm(route, draft),
          onCreateClient: (draft) {
            route.draft = draft;
            push(PanelRoute(PanelKind.clientForm, fromAppointmentForm: true));
          },
          onSaved: () async {
            await refresh();
            goBack();
          },
        );
      case PanelKind.serviceForm:
        return ServiceFormPage(
          key: ValueKey('service-form-${route.id}'),
          db: _db,
          serviceId: route.entityId,
          onBack: goBack,
          onActiveChanged: (service, previousValue, active) =>
              changeServiceActive(service, previousValue, active),
          onSaved: () async {
            await refresh();
            goBack();
          },
        );
      case PanelKind.agendaDay:
        return AgendaDayPage(db: _db, controller: this, dataVersion: version, day: route.date!);
      case PanelKind.whatsappPreview:
        return MessagePreviewPage(
          initialText: route.message!,
          phone: route.phone,
          title: route.title ?? 'Mensaje de WhatsApp',
          channel: route.messageChannel,
          onBack: goBack,
        );
    }
  }

  Widget _bottomNavigationBar() {
    final current = _route.section ?? AppSection.inicio;
    return BottomNavigationBar(
      key: const ValueKey('main-bottom-navigation'),
      currentIndex: AppSection.values.indexOf(current),
      type: BottomNavigationBarType.fixed,
      backgroundColor: AppColors.surface,
      selectedItemColor: accent,
      unselectedItemColor: AppColors.secondaryText,
      selectedFontSize: 10,
      unselectedFontSize: 10,
      iconSize: 20,
      onTap: (index) => openSection(AppSection.values[index]),
      items: [
        for (final section in AppSection.values)
          BottomNavigationBarItem(icon: Icon(section.icon, key: ValueKey('menu-${section.label}')), label: section.label),
      ],
    );
  }

  Widget _undoBar() => Positioned(
        left: 12,
        right: 12,
        bottom: 12,
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(
              reverse: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final pending in _pendingUndos.values.toList().reversed)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Material(
                        elevation: 8,
                        color: const Color(0xFF1D4965),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          child: Row(children: [
                            Expanded(child: Text(
                              pending.label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.lightText, fontWeight: FontWeight.w600),
                            )),
                            TextButton(
                              onPressed: () => _undoPending(pending.id),
                              child: const Text('Deshacer'),
                            ),
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final routeEntries = <PanelRoute>[..._stack, _route];
    final outgoing = _outgoingRoute;
    if (outgoing != null && !routeEntries.any((item) => item.id == outgoing.id)) {
      routeEntries.add(outgoing);
    }
    final colorScheme = Theme.of(context).colorScheme.copyWith(
      primary: accent,
      onPrimary: AppColors.onAccent,
      surface: AppColors.surface,
      onSurface: AppColors.lightText,
      outline: const Color(0xFF55718D),
    );
    return PopScope<Object?>(
      canPop: _stack.isEmpty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _stack.isNotEmpty) goBack();
      },
      child: Theme(
        data: Theme.of(context).copyWith(colorScheme: colorScheme),
        child: Scaffold(
          body: SafeArea(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (details) {
                _edgeSwipeActive = details.localPosition.dx <= 24 && _stack.isNotEmpty;
                _edgeSwipeDistance = 0;
              },
              onHorizontalDragUpdate: (details) {
                if (_edgeSwipeActive) _edgeSwipeDistance += details.primaryDelta ?? 0;
              },
              onHorizontalDragEnd: (details) {
                if (_edgeSwipeActive && _edgeSwipeDistance > 80) goBack();
                _edgeSwipeActive = false;
                _edgeSwipeDistance = 0;
              },
              child: Stack(children: [
                for (final entry in routeEntries)
                  Positioned.fill(
                    key: ValueKey('route-pane-${entry.id}'),
                    child: Offstage(
                      offstage: entry.id != _route.id && entry.id != _outgoingRoute?.id,
                      child: TickerMode(
                        enabled: entry.id == _route.id || entry.id == _outgoingRoute?.id,
                        child: IgnorePointer(
                          ignoring: entry.id != _route.id,
                          child: _RouteWindow(
                            key: ValueKey('route-window-${entry.id}'),
                            exiting: entry.id == _outgoingRoute?.id,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
                              child: _renderPanelFor(entry),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_pendingUndos.isNotEmpty) _undoBar(),
              ]),
            ),
          ),
          bottomNavigationBar: _route.kind == PanelKind.section && !_route.fromAppointmentForm
              ? _bottomNavigationBar()
              : null,
        ),
      ),
    );
  }
}

class _RouteWindow extends StatefulWidget {
  const _RouteWindow({super.key, required this.child, required this.exiting});
  final Widget child;
  final bool exiting;

  @override
  State<_RouteWindow> createState() => _RouteWindowState();
}

class _RouteWindowState extends State<_RouteWindow> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 250),
    reverseDuration: const Duration(milliseconds: 230),
  );
  late final Animation<double> _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0.035, 0.012), end: Offset.zero,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant _RouteWindow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exiting != widget.exiting) {
      if (widget.exiting) {
        _controller.reverse();
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _fade, child: SlideTransition(position: _slide, child: widget.child),
  );
}
