import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/appointment.dart';
import '../utils/date_utils_es.dart';

/// Recordatorios locales para la dueña antes de cada cita programada.
///
/// Solo actúa en Android; en el resto de plataformas (incluidas las pruebas) no hace nada.
class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  /// Opciones de antelación en minutos; 0 desactiva los recordatorios.
  static const leadOptions = <int, String>{
    0: 'Desactivado',
    30: '30 minutos antes',
    60: '1 hora antes',
    120: '2 horas antes',
    1440: '1 día antes',
  };

  static const _channelId = 'recordatorios_citas';
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  bool get isSupported => !kIsWeb && Platform.isAndroid;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<bool> _ensureInitialized() async {
    if (!isSupported) return false;
    if (_initialized) return true;
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
    );
    _initialized = true;
    return true;
  }

  static String _dayText(DateTime appointment, DateTime reference) {
    if (DateUtils.isSameDay(appointment, reference)) return 'Hoy';
    final text = relativeAppointmentDate(appointment, reference);
    return text.substring(0, 1).toUpperCase() + text.substring(1);
  }

  /// Pide el permiso de notificaciones (Android 13+). Devuelve si quedaron permitidas.
  Future<bool> requestPermission() async {
    if (!await _ensureInitialized()) return false;
    final granted = await _android?.requestNotificationsPermission();
    return granted ?? await _android?.areNotificationsEnabled() ?? false;
  }

  /// Reprograma todos los recordatorios a partir de las próximas citas programadas.
  Future<void> sync(List<Appointment> upcoming, {required int minutesBefore}) async {
    try {
      if (!await _ensureInitialized()) return;
      await _plugin.cancelAllPendingNotifications();
      if (minutesBefore <= 0) return;
      final now = DateTime.now();
      for (final appointment in upcoming) {
        final fireAt = appointment.dateTime.subtract(Duration(minutes: minutesBefore));
        if (!fireAt.isAfter(now)) continue;
        await _plugin.zonedSchedule(
          id: appointment.id,
          title: 'Cita con ${appointment.clientName}',
          body: '${_dayText(appointment.dateTime, fireAt)} a las ${formatTime(appointment.dateTime)}'
              '${appointment.servicesText == null ? '' : ' · ${appointment.servicesText}'}',
          // The absolute instant is what matters for a one-off alarm, so UTC avoids needing the device time zone name.
          scheduledDate: tz.TZDateTime.from(fireAt, tz.UTC),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              'Recordatorios de citas',
              channelDescription: 'Aviso antes de cada cita programada',
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          // Inexact alarms avoid the special exact-alarm permission; Android may delay them a few minutes.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (error) {
      debugPrint('No se pudieron programar los recordatorios: $error');
    }
  }
}
