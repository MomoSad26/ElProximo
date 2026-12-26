import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../app_version.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/time_picker_12h.dart';
import '../../data/app_database.dart';
import '../../services/reminder_service.dart';
import '../../utils/date_utils_es.dart';
import '../../utils/shift_schedule.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.db, required this.initialSettings, required this.onSaved, required this.onDataReplaced});
  final AppDatabase db;
  final Map<String, String> initialSettings;
  final Future<void> Function() onSaved;

  /// Se llama después de importar una copia, que sustituye todos los datos.
  final Future<void> Function() onDataReplaced;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _business;
  late final TextEditingController _owner;
  late final TextEditingController _currency;
  late int _selectedColor;
  late int _reminderMinutes;
  final Map<int, List<String>> _shifts = {};
  static const _weekdays = {1: 'Lunes', 2: 'Martes', 3: 'Miércoles', 4: 'Jueves', 5: 'Viernes', 6: 'Sábado', 7: 'Domingo'};
  bool _saving = false;
  bool _backupBusy = false;
  static const _colors = <(String, int)>[
    ('Turquesa', 0xFF62DCEB),
    ('Dorado claro', 0xFFF3C969),
    ('Rosa empolvado', 0xFFEF9CB0),
    ('Malva', 0xFFBDA2E8),
    ('Coral', 0xFFFF9E8E),
    ('Verde salvia', 0xFF8CC7AC),
    ('Azul claro', 0xFF91C4F2),
  ];

  @override
  void initState() {
    super.initState();
    _business = TextEditingController(text: widget.initialSettings['nombre_negocio'] ?? 'Mi negocio de uñas');
    _owner = TextEditingController(text: widget.initialSettings['nombre_duena'] ?? 'Dueña');
    _currency = TextEditingController(text: widget.initialSettings['simbolo_moneda'] ?? r'$');
    _selectedColor = int.tryParse((widget.initialSettings['color_acento'] ?? '0xFF62DCEB').replaceFirst('0x', ''), radix: 16) ?? 0xFF62DCEB;
    final minutes = int.tryParse(widget.initialSettings['recordatorio_minutos'] ?? '') ?? 0;
    _reminderMinutes = ReminderService.leadOptions.containsKey(minutes) ? minutes : 0;
    String two(int n) => n.toString().padLeft(2, '0');
    for (final entry in parseShiftSchedule(widget.initialSettings['turnos_configurados']).entries) {
      _shifts[entry.key] = [for (final minute in entry.value) '${two(minute ~/ 60)}:${two(minute % 60)}'];
    }
  }

  @override
  void dispose() { _business.dispose(); _owner.dispose(); _currency.dispose(); super.dispose(); }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    if (_business.text.trim().isEmpty || _owner.text.trim().isEmpty || _currency.text.trim().isEmpty) {
      _showMessage('Completa el nombre del negocio, el nombre de la dueña y el símbolo de moneda.');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.db.saveSettings({
        'nombre_negocio': _business.text.trim(),
        'nombre_duena': _owner.text.trim(),
        'simbolo_moneda': _currency.text.trim(),
        'color_acento': '0x${_selectedColor.toRadixString(16).padLeft(8, '0').toUpperCase()}',
      });
      await widget.onSaved();
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _editShifts(int weekday) async {
    // Same 12-hour picker as the appointment form: no clock face.
    var draft = const TimeOfDay(hour: 10, minute: 0);
    final picked = await showDialog<TimeOfDay>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Nuevo turno · ${_weekdays[weekday]}'),
          content: SizedBox(
            width: 260,
            height: 150,
            child: TwelveHourTimePickerField(
              value: draft,
              onChanged: (value) => setDialogState(() => draft = value),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, draft), child: const Text('Agregar')),
          ],
        ),
      ),
    );
    if (picked == null) return;
    final value = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    final list = _shifts.putIfAbsent(weekday, () => []);
    if (list.contains(value)) { _showMessage('Ese turno ya está configurado.'); return; }
    list.add(value); list.sort();
    await _persistShifts();
  }

  /// Turnos se guardan como "HH:mm" (24 h) pero se muestran en 12 h, como el resto de la app.
  static String _shiftLabel(String value) {
    final parts = value.split(':');
    final hour = int.tryParse(parts.first);
    final minute = parts.length == 2 ? int.tryParse(parts[1]) : null;
    return hour == null || minute == null ? value : formatTimeParts(hour, minute);
  }

  Future<void> _persistShifts() async {
    await widget.db.saveSettings({'turnos_configurados': jsonEncode({for (final e in _shifts.entries) e.key.toString(): e.value})});
    if (mounted) setState(() {});
    await widget.onSaved();
  }

  Future<void> _changeReminder(int minutes) async {
    if (minutes > 0) {
      final granted = await ReminderService.instance.requestPermission();
      if (!granted) {
        _showMessage('Android no permite mostrar notificaciones. Actívalas para ElPróximo! en los ajustes del teléfono.');
      }
    }
    setState(() => _reminderMinutes = minutes);
    await widget.db.saveSettings({'recordatorio_minutos': '$minutes'});
    await widget.onSaved();
  }

  Future<void> _exportBackup() async {
    setState(() => _backupBusy = true);
    try {
      final bytes = await widget.db.exportBackup();
      final now = DateTime.now();
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Guardar copia de seguridad',
        fileName: 'ElPróximo!_copia_${dateKey(now)}.db',
        bytes: bytes,
      );
      if (saved == null) return;
      await widget.db.saveSettings({'ultima_copia': now.toIso8601String()});
      await widget.onSaved();
      _showMessage('Copia guardada. Guárdala fuera del teléfono (Drive, correo o un ordenador).');
    } catch (error) {
      _showMessage('No se pudo crear la copia: $error');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _importBackup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restaurar copia'),
        content: const Text('Se reemplazarán TODAS las clientas, citas, servicios y ajustes actuales por los de la copia. '
            'Los datos actuales se guardan aparte en el teléfono por si necesitas recuperarlos. ¿Continuar?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Restaurar')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _backupBusy = true);
    try {
      final file = await FilePicker.pickFile(dialogTitle: 'Elige la copia de ElPróximo! (.db)');
      if (file == null) return;
      await widget.db.importBackup(await file.readAsBytes());
      await widget.onDataReplaced();
      _showMessage('Copia restaurada.');
    } on BackupImportException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('No se pudo restaurar la copia: $error');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Widget _card(List<Widget> children) => Card(child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      ));

  @override
  Widget build(BuildContext context) {
    final lastBackup = DateTime.tryParse(widget.initialSettings['ultima_copia'] ?? '');
    return ListView(children: [
      const Padding(padding: EdgeInsets.only(bottom: 5), child: Text('Ajustes', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
      const Text('Personaliza el nombre y la apariencia del negocio.', style: TextStyle(color: AppColors.secondaryText)),
      const SizedBox(height: 18),
      _card([
        TextField(controller: _business, decoration: const InputDecoration(labelText: 'Nombre del negocio')),
        const SizedBox(height: 12),
        TextField(controller: _owner, decoration: const InputDecoration(labelText: 'Nombre de la dueña')),
        const SizedBox(height: 12),
        TextField(controller: _currency, decoration: const InputDecoration(labelText: 'Símbolo de moneda', hintText: r'$')),
        const SizedBox(height: 18),
        const Text('Color de acento', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 10, children: _colors.map((option) {
          final selected = _selectedColor == option.$2;
          return Tooltip(message: option.$1, child: InkWell(
            key: ValueKey('accent-${option.$2}'),
            onTap: () => setState(() => _selectedColor = option.$2),
            borderRadius: BorderRadius.circular(22),
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Color(option.$2),
                shape: BoxShape.circle,
                // Light ring on the dark card marks the selection; the old navy ring was invisible.
                border: Border.all(color: selected ? AppColors.lightText : AppColors.mutedText, width: selected ? 3 : 2),
              ),
              child: selected ? const Icon(Icons.check_rounded, color: AppColors.onAccent) : null,
            ),
          ));
        }).toList()),
        const SizedBox(height: 8),
        Text(_colors.firstWhere((o) => o.$2 == _selectedColor, orElse: () => ('Color personalizado', _selectedColor)).$1, style: const TextStyle(color: AppColors.secondaryText, fontSize: 12)),
        const SizedBox(height: 20),
        FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_rounded), label: Text(_saving ? 'Guardando…' : 'Guardar ajustes')),
      ]),
      const SizedBox(height: 12),
      _card([
        const Text('Configuración de turnos', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 6),
        const Text('Agrega las horas fijas en que atiendes cada día. Los turnos se usan al crear citas y compartir disponibilidad.', style: TextStyle(color: AppColors.secondaryText)),
        const SizedBox(height: 8),
        for (final entry in _weekdays.entries) ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(entry.value, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: (_shifts[entry.key]?.isEmpty ?? true) ? const Text('Sin turnos') : Wrap(spacing: 6, children: [for (final time in _shifts[entry.key]!) InputChip(label: Text(_shiftLabel(time)), onDeleted: () { _shifts[entry.key]!.remove(time); _persistShifts(); })]),
          trailing: IconButton(tooltip: 'Agregar turno', onPressed: () => _editShifts(entry.key), icon: const Icon(Icons.add_circle_outline)),
        ),
      ]),
      const SizedBox(height: 12),
      _card([
        const Text('Recordatorios', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 8),
        const Text('Recibe una notificación en este teléfono antes de cada cita programada.', style: TextStyle(color: AppColors.secondaryText)),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: _reminderMinutes,
          decoration: const InputDecoration(labelText: 'Avisarme'),
          items: [
            for (final entry in ReminderService.leadOptions.entries) DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: (value) {
            if (value != null && value != _reminderMinutes) _changeReminder(value);
          },
        ),
        const SizedBox(height: 8),
        const Text('Android puede retrasar el aviso unos minutos para ahorrar batería.', style: TextStyle(color: AppColors.hintText, fontSize: 12)),
      ]),
      const SizedBox(height: 12),
      _card([
        const Text('Copia de seguridad', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 8),
        const Text('Tus datos solo están en este teléfono. Si se pierde, se rompe o desinstalas la app, se pierden. '
            'Guarda una copia con regularidad fuera del teléfono.', style: TextStyle(color: AppColors.secondaryText)),
        const SizedBox(height: 8),
        Text(lastBackup == null ? 'Todavía no has guardado ninguna copia.' : 'Última copia: ${formatDateCompact(lastBackup)} · ${formatTime(lastBackup)}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(onPressed: _backupBusy ? null : _exportBackup, icon: const Icon(Icons.download_rounded), label: const Text('Guardar copia')),
          OutlinedButton.icon(onPressed: _backupBusy ? null : _importBackup, icon: const Icon(Icons.restore_page_outlined), label: const Text('Restaurar copia')),
        ]),
      ]),
      const SizedBox(height: 12),
      _card([
        const Text('Sobre la app', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 8),
        const Text('ElPróximo! v$appVersion · Datos guardados localmente en el dispositivo.'),
        const SizedBox(height: 4),
        const Text('No se envían mensajes automáticamente. La app abre WhatsApp con el texto preparado para que tú lo revises y envíes.', style: TextStyle(color: AppColors.secondaryText)),
      ]),
      const SizedBox(height: 20),
    ]);
  }
}
