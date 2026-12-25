import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/time_picker_12h.dart';
import '../../data/app_database.dart';
import '../../models/appointment_status.dart';
import '../../models/client.dart';
import '../../models/service.dart';
import '../../utils/date_utils_es.dart';
import '../../utils/text_normalizer.dart';

class AppointmentFormPage extends StatefulWidget {
  const AppointmentFormPage({super.key, required this.db, required this.onSaved, required this.onCreateClient, required this.onOpenCatalog,
    required this.onBack, required this.currency, this.dataVersion = 0, this.initialId, this.initialClientId, this.initialDate, this.initialDraft,
    this.resetStatusOnSave = false});
  final AppDatabase db;
  final Future<void> Function() onSaved;
  final void Function(Map<String, dynamic> draft) onCreateClient;
  final void Function(Map<String, dynamic> draft) onOpenCatalog;
  final VoidCallback onBack;
  final String Function(num amount) currency;

  /// Cambia cuando se modifican datos en otra ventana (por ejemplo, un servicio nuevo en el catálogo).
  final int dataVersion;
  final int? initialId;
  final int? initialClientId;
  final DateTime? initialDate;
  final Map<String, dynamic>? initialDraft;
  final bool resetStatusOnSave;

  @override
  State<AppointmentFormPage> createState() => _AppointmentFormPageState();
}

class _AppointmentFormPageState extends State<AppointmentFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _searchClient = TextEditingController();
  final _totalController = TextEditingController();
  final _noteController = TextEditingController();
  List<Client> _clients = [];
  List<Service> _services = [];

  /// Servicios inactivos que la cita ya tenía; se muestran como «histórico» para poder conservarlos.
  final List<Service> _historicServices = [];
  final Set<int> _selectedServices = {};
  int? _clientId;
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  bool _manualTotal = false;
  bool _updatingTotal = false;
  bool _loading = true;
  bool _saving = false;
  String _clientQuery = '';
  bool _clientSelectorOpen = false;
  List<TimeOfDay> _dayShifts = [];
  final Set<int> _reservedShifts = {};
  int? _selectedShiftMinutes;

  @override
  void initState() {
    super.initState();
    _totalController.addListener(_onTotalChanged);
    _load();
  }

  @override
  void didUpdateWidget(covariant AppointmentFormPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Returning from the catalog: pick up new or edited services without losing the form.
    if (oldWidget.dataVersion != widget.dataVersion && !_loading) { _reloadCatalog(); _loadDayShifts(); }
  }

  void _onTotalChanged() {
    if (!_updatingTotal && !_manualTotal) {
      _manualTotal = true;
      if (mounted) setState(() {});
    }
  }

  /// Clientas activas más la seleccionada, aunque esté archivada, para no perderla al editar.
  Future<List<Client>> _loadClients(int? selectedId) async {
    final clients = await widget.db.getClients(includeInactive: false);
    if (selectedId != null && !clients.any((client) => client.id == selectedId)) {
      final selected = await widget.db.getClient(selectedId);
      if (selected != null) clients.add(selected);
    }
    return clients;
  }

  List<Service> get _allServices => [..._services, ..._historicServices.where((h) => !_services.any((s) => s.id == h.id))];

  Future<void> _reloadCatalog() async {
    final services = await widget.db.getServices(activeOnly: true);
    if (!mounted) return;
    setState(() {
      _services = services;
      if (!_manualTotal) _recalculateTotal();
    });
  }

  Future<void> _load() async {
    final services = await widget.db.getServices(activeOnly: true);
    var clientId = widget.initialClientId;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime? date = widget.initialDate ?? today;
    date = DateTime(date.year, date.month, date.day);
    if (date.isBefore(today)) date = today;
    TimeOfDay? time = TimeOfDay.now();
    final selected = <int>{};
    final historic = <Service>[];
    var note = '';
    var total = 0.0;
    var manual = false;
    if (widget.initialDraft != null) {
      final draft = widget.initialDraft!;
      clientId = draft['clientId'] as int? ?? clientId;
      date = draft['date'] as DateTime? ?? date;
      time = draft['time'] as TimeOfDay? ?? time;
      selected.addAll((draft['services'] as List<dynamic>? ?? []).whereType<int>());
      historic.addAll((draft['historicServices'] as List<dynamic>? ?? []).whereType<Service>());
      note = draft['note'] as String? ?? '';
      total = (draft['total'] as num?)?.toDouble() ?? 0;
      manual = draft['manualTotal'] as bool? ?? false;
    } else if (widget.initialId != null) {
      final appointment = await widget.db.getAppointment(widget.initialId!);
      if (appointment != null) {
        clientId = appointment.clientId;
        final dateTime = appointment.dateTime;
        if (widget.resetStatusOnSave) {
          final now = DateTime.now();
          date = DateTime(now.year, now.month, now.day);
          time = TimeOfDay.now();
        } else {
          date = DateTime(dateTime.year, dateTime.month, dateTime.day);
          time = TimeOfDay(hour: dateTime.hour, minute: dateTime.minute);
        }
        note = appointment.note ?? '';
        total = appointment.total;
        for (final service in appointment.services) {
          final serviceId = service.serviceId;
          if (serviceId == null) continue;
          selected.add(serviceId);
          if (!services.any((s) => s.id == serviceId)) {
            historic.add(Service(id: serviceId, name: service.name, price: service.price, active: false));
          }
        }
        final snapshotSum = appointment.services.fold<double>(0, (sum, item) => sum + item.price);
        manual = (snapshotSum - total).abs() > 0.005;
      }
    }
    // Evita que un borrador o una ruta antigua deje seleccionada una fecha pasada.
    final normalizedDate = DateTime(date.year, date.month, date.day);
    final currentDate = DateTime.now();
    final currentDay = DateTime(currentDate.year, currentDate.month, currentDate.day);
    date = normalizedDate.isBefore(currentDay) ? currentDay : normalizedDate;
    final clients = await _loadClients(clientId);
    if (!mounted) return;
    setState(() {
      _clients = clients;
      _services = services;
      _historicServices
        ..clear()
        ..addAll(historic);
      _clientId = clientId;
      _clientQuery = '';
      _clientSelectorOpen = false;
      _searchClient.text = _labelForSelectedClient(clients, clientId);
      _selectedDate = date;
      _selectedTime = time;
      _selectedServices.addAll(selected);
      _noteController.text = note;
      _manualTotal = manual;
      _setTotal(total);
      _loading = false;
    });
    if (!_manualTotal) _recalculateTotal();
    await _loadDayShifts();
  }

  Future<void> _loadDayShifts() async {
    final day = _selectedDate;
    if (day == null) return;
    final settings = await widget.db.getSettings();
    List<String> raw = [];
    try { raw = ((jsonDecode(settings['turnos_configurados'] ?? '{}') as Map<String, dynamic>)[day.weekday.toString()] as List?)?.whereType<String>().toList() ?? []; } catch (_) {}
    final start = DateTime(day.year, day.month, day.day);
    final appointments = await widget.db.getAppointmentsBetween(start, start.add(const Duration(days: 1)));
    final reserved = <int>{};
    for (final appointment in appointments) {
      if (appointment.id == widget.initialId || appointment.status != AppointmentStatus.programada) continue;
      final minute = appointment.dateTime.hour * 60 + appointment.dateTime.minute;
      int? nearest; var distance = 61;
      for (final item in raw) {
        final parts = item.split(':'); if (parts.length != 2) continue;
        final slot = int.parse(parts[0]) * 60 + int.parse(parts[1]);
        final delta = (minute - slot).abs();
        if (delta < distance && delta <= 60) { nearest = slot; distance = delta; }
      }
      if (nearest != null) reserved.add(nearest);
    }
    if (!mounted) return;
    setState(() {
      _dayShifts = raw.map((item) { final p = item.split(':'); return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])); }).toList();
      _reservedShifts..clear()..addAll(reserved);
      if (_selectedShiftMinutes != null && reserved.contains(_selectedShiftMinutes)) _selectedShiftMinutes = null;
    });
  }

  Widget _shiftChoices() {
    if (_dayShifts.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Turnos configurados', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 4, children: [for (final time in _dayShifts) (() {
        final minutes = time.hour * 60 + time.minute; final reserved = _reservedShifts.contains(minutes);
        return ChoiceChip(label: Text('${time.format(context)}${reserved ? ' · Reservado' : ''}'), selected: !reserved && _selectedShiftMinutes == minutes,
          onSelected: reserved ? null : (_) { setState(() { _selectedShiftMinutes = minutes; _selectedTime = time; }); });
      })()]),
      const SizedBox(height: 6),
    ]);
  }

  void _setTotal(double value) {
    _updatingTotal = true;
    _totalController.text = value.toStringAsFixed(value.truncateToDouble() == value ? 0 : 2);
    _updatingTotal = false;
  }

  double get _selectedServicesSum =>
      _allServices.where((s) => _selectedServices.contains(s.id)).fold<double>(0, (sum, s) => sum + s.price);

  void _recalculateTotal() => _setTotal(_selectedServicesSum);

  Map<String, dynamic> _draft() => {
    'clientId': _clientId,
    'date': _selectedDate,
    'time': _selectedTime,
    'services': _selectedServices.toList(),
    'historicServices': List<Service>.of(_historicServices),
    'note': _noteController.text,
    'total': double.tryParse(_totalController.text.trim().replaceAll(',', '.')) ?? 0,
    'manualTotal': _manualTotal,
  };

  @override
  void dispose() {
    _searchClient.dispose();
    _totalController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final currentSelection = _selectedDate ?? today;
    final normalizedSelection = DateTime(
      currentSelection.year,
      currentSelection.month,
      currentSelection.day,
    );
    final initialDate = normalizedSelection.isBefore(today) ? today : normalizedSelection;
    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: DateTime(2100),
      locale: const Locale('es'),
      helpText: 'Selecciona la fecha de la cita',
    );
    if (selected != null) {
      setState(() { _selectedDate = DateTime(selected.year, selected.month, selected.day); _selectedShiftMinutes = null; });
      await _loadDayShifts();
    }
  }

  String _labelForSelectedClient(List<Client> clients, int? id) {
    if (id == null) return '';
    for (final client in clients) {
      if (client.id == id) return client.displayName;
    }
    return '';
  }

  void _openClientSelector() {
    if (_clientSelectorOpen) return;
    setState(() {
      _clientSelectorOpen = true;
      _clientQuery = '';
      _searchClient.clear();
    });
  }

  void _closeClientSelector() {
    setState(() {
      _clientSelectorOpen = false;
      _clientQuery = '';
      _searchClient.text = _labelForSelectedClient(_clients, _clientId);
    });
  }

  void _selectClient(Client client) {
    setState(() {
      _clientId = client.id;
      _searchClient.text = _labelForSelectedClient(_clients, _clientId);
      _clientQuery = '';
      _clientSelectorOpen = false;
    });
  }

  Widget _clientSelector() {
    final query = normalizeSearch(_clientQuery);
    final filtered = _clients.where((client) {
      final searchable = normalizeSearch('${client.name} ${client.phone ?? ''}');
      return query.isEmpty || searchable.contains(query);
    }).toList();

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: AppColors.surfaceBorder),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _searchClient,
            readOnly: !_clientSelectorOpen,
            onTap: _openClientSelector,
            onChanged: (value) => setState(() {
              _clientSelectorOpen = true;
              _clientQuery = value;
            }),
            decoration: InputDecoration(
              labelText: 'Clienta *',
              prefixIcon: const Icon(Icons.person_search_rounded),
              suffixIcon: IconButton(
                tooltip: _clientSelectorOpen ? 'Cerrar lista' : 'Mostrar clientas',
                onPressed: _clientSelectorOpen ? _closeClientSelector : _openClientSelector,
                icon: Icon(_clientSelectorOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded),
              ),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            ),
          ),
          if (_clientSelectorOpen) ...[
            const Divider(height: 1, color: AppColors.surfaceBorder),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  if (_clients.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('No hay clientas'),
                    )
                  else if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('No se encontraron clientas'),
                    )
                  else
                    ...filtered.map((client) {
                      final phone = client.phone?.trim() ?? '';
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.person_outline_rounded),
                        title: Text(client.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: phone.isEmpty ? null : Text(phone),
                        onTap: () => _selectClient(client),
                      );
                    }),
                  const Divider(height: 1, color: AppColors.surfaceBorder),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.person_add_alt_1_rounded),
                    title: const Text('Crear nueva clienta'),
                    onTap: () => widget.onCreateClient(_draft()),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Avisa si ya hay otra cita abierta a menos de una hora. La dueña decide si continuar.
  Future<bool> _confirmOverlap(DateTime dateTime) async {
    final nearby = await widget.db.getOpenAppointmentsNear(dateTime, excludingId: widget.initialId);
    if (nearby.isEmpty || !mounted) return true;
    final lines = nearby.map((appointment) => '• ${formatTime(appointment.dateTime)} · ${appointment.clientName}').join('\n');
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ya tienes una cita cerca de esa hora'),
        content: Text('${formatDateCompact(dateTime)}, a menos de una hora:\n\n$lines\n\n¿Quieres guardar la cita de todas formas?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cambiar hora')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Guardar igualmente')),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _showAppointmentDateError(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Aceptar'),
          ),
        ],
      ),
    );
  }

  Future<bool> _validateFutureDateTime(DateTime dateTime) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final appointmentDate = DateTime(dateTime.year, dateTime.month, dateTime.day);

    if (appointmentDate.isBefore(today)) {
      await _showAppointmentDateError(
        'No puedes agendar una cita en una fecha anterior a hoy.',
      );
      return false;
    }

    // Una hora en el minuto actual también se considera pasada: se exige que sea futura.
    if (DateUtils.isSameDay(appointmentDate, today) && !dateTime.isAfter(now)) {
      await _showAppointmentDateError('La hora ya pasó hoy.');
      return false;
    }

    return true;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_clientId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Selecciona una clienta.')));
      return;
    }
    if (_selectedDate == null || _selectedTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La fecha y la hora son obligatorias.')));
      return;
    }
    if (_selectedServices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Selecciona al menos un servicio activo.')));
      return;
    }
    final total = double.tryParse(_totalController.text.trim().replaceAll(',', '.'));
    if (total == null || total.isNaN || total.isInfinite || total < 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('El precio total debe ser un número mayor o igual que cero.')));
      return;
    }
    var dateTime = DateTime(
      _selectedDate!.year,
      _selectedDate!.month,
      _selectedDate!.day,
      _selectedTime!.hour,
      _selectedTime!.minute,
    );
    if (!await _validateFutureDateTime(dateTime)) return;
    if (!mounted) return;
    if (_selectedShiftMinutes == null) {
      final minute = dateTime.hour * 60 + dateTime.minute;
      TimeOfDay? nearbyShift;
      var nearestDistance = 61;
      for (final shift in _dayShifts) {
        final slotMinute = shift.hour * 60 + shift.minute;
        final distance = (minute - slotMinute).abs();
        if (distance <= 60 && distance < nearestDistance) { nearbyShift = shift; nearestDistance = distance; }
      }
      final suggestedShift = nearbyShift;
      if (suggestedShift != null && _reservedShifts.contains(suggestedShift.hour * 60 + suggestedShift.minute)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ese turno ya está reservado. Elige otro turno o una hora fuera de su margen.')));
        return;
      }
      if (suggestedShift != null) {
        if (!mounted) return;
        final shiftLabel = suggestedShift.format(context);
        final accepted = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
          content: Text('¿Desea guardar la cita para el turno de las $shiftLabel?'),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Aceptar'))],
        ));
        if (accepted == true) dateTime = DateTime(dateTime.year, dateTime.month, dateTime.day, suggestedShift.hour, suggestedShift.minute);
      }
    }
    if (!await _validateFutureDateTime(dateTime)) return;

    setState(() => _saving = true);
    try {
      if (!await _confirmOverlap(dateTime)) return;
      // Si la confirmación de solapamiento tardó, vuelve a validar justo antes de guardar.
      if (!await _validateFutureDateTime(dateTime)) return;
      await widget.db.saveAppointment(
        id: widget.initialId,
        clientId: _clientId!,
        dateTime: dateTime,
        serviceIds: _selectedServices.toList(),
        total: total,
        nota: _noteController.text,
        resetStatus: widget.resetStatusOnSave,
      );
      await widget.onSaved();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar la cita: $error')));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final services = _allServices;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [OutlinedButton.icon(onPressed: widget.onBack, icon: const Icon(Icons.arrow_back_rounded, size: 18), label: const Text('Volver')), const SizedBox(width: 12), Expanded(child: Text(widget.initialId == null ? 'Agregar cita' : widget.resetStatusOnSave ? 'Reprogramar cita' : 'Editar cita', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)))]),
      const SizedBox(height: 10),
      if (services.isEmpty) Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFF3B3219), borderRadius: BorderRadius.circular(12)), child: Row(children: [const Expanded(child: Text('El catálogo está vacío. Agrega un servicio antes de guardar una cita.')), TextButton(onPressed: () => widget.onOpenCatalog(_draft()), child: const Text('Abrir Catálogo'))])),
      Expanded(child: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          _clientSelector(),
          const SizedBox(height: 8),
          // Date above time, each at full width, so the time parts keep their large touch targets.
          OutlinedButton.icon(onPressed: _pickDate, icon: const Icon(Icons.calendar_today_rounded), label: Text(_selectedDate == null ? 'Elegir fecha *' : formatDateCompact(_selectedDate!))),
          const SizedBox(height: 12),
          TwelveHourTimePickerField(
            value: _selectedTime ?? TimeOfDay.now(),
            onChanged: (selected) => setState(() { _selectedTime = selected; _selectedShiftMinutes = null; }),
          ),
          _shiftChoices(),
          const SizedBox(height: 18),
          const Text('Servicios *', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 6),
          if (services.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('No hay servicios activos. El guardado queda bloqueado hasta que agregues uno.'))
          else ...services.map((service) {
            final selected = _selectedServices.contains(service.id);
            return CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${service.name}${service.active ? '' : ' · Inactivo (histórico)'}'),
              subtitle: Text(widget.currency(service.price)),
              value: selected,
              onChanged: (value) {
                setState(() {
                  if (value == true) {
                    _selectedServices.add(service.id);
                  } else {
                    _selectedServices.remove(service.id);
                  }
                  if (!_manualTotal) _recalculateTotal();
                });
              },
            );
          }),
          const SizedBox(height: 12),
          TextFormField(
            controller: _totalController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: false),
            decoration: const InputDecoration(labelText: 'Precio total *', helperText: 'Se calcula desde los servicios; puedes modificarlo manualmente.'),
            validator: (value) { final number = double.tryParse((value ?? '').trim().replaceAll(',', '.')); return number == null || number.isNaN || number.isInfinite || number < 0 ? 'Introduce un precio válido mayor o igual que cero.' : null; },
          ),
          if (_manualTotal) Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () { setState(() { _manualTotal = false; _recalculateTotal(); }); }, icon: const Icon(Icons.refresh_rounded), label: const Text('Volver a calcular desde los servicios'))),
          const SizedBox(height: 12),
          TextFormField(controller: _noteController, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'Nota', hintText: 'Información adicional de la cita', alignLabelWithHint: true)),
          const SizedBox(height: 18),
          FilledButton.icon(onPressed: _saving || services.isEmpty ? null : _save, icon: const Icon(Icons.save_rounded), label: Text(_saving ? 'Guardando…' : 'Guardar cita')),
        ]),
      )),
    ]);
  }
}
