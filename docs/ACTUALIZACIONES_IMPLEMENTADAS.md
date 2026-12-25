# Registro técnico de actualizaciones implementadas

> Se omiten el cambio de nombre visible y el selector individual de contacto en el formulario de clienta. La importación masiva sí está incluida.

## Turnos configurables

Se almacenan en Ajustes, por día 1–7, como horas HH:mm en `turnos_configurados`. Se pueden agregar/eliminar y se guardan en preferencias locales.

~~~dart
  Future<void> _editShifts(int weekday) async {
    final picked = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 10, minute: 0));
    if (picked == null) return;
    final value = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    final list = _shifts.putIfAbsent(weekday, () => []);
    if (list.contains(value)) { _showMessage('Ese turno ya está configurado.'); return; }
    list.add(value); list.sort();
    await _persistShifts();
  }

  Future<void> _persistShifts() async {
    await widget.db.saveSettings({'turnos_configurados': jsonEncode({for (final e in _shifts.entries) e.key.toString(): e.value})});
    if (mounted) setState(() {});
    await widget.onSaved();
  }

~~~

## Turnos en citas

El formulario lee las horas fijas del día y las citas Programada. La cita asigna el turno más cercano dentro de 60 minutos. Pendientes de cerrar no ocupan turnos. Los ocupados se deshabilitan. La hora manual sigue disponible: si está cerca de un turno libre, Aceptar ajusta la cita a la hora configurada; Cancelar mantiene la hora manual y reserva el turno. Si el turno más cercano está ocupado, se bloquea para evitar duplicado.

~~~dart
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

~~~

~~~dart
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
~~~

## Compartir disponibilidad desde Agenda

Hay opciones para esta semana (hoy a domingo) y próxima semana (lunes a domingo). Se omiten días vacíos. Para hoy solo se incluye a partir de ahora más seis horas. Citas Programada ocupan los turnos; el texto usa `*Reservado*` para negrita de WhatsApp. Se abre la vista previa editable y después WhatsApp.

~~~dart
  Future<void> prepareShiftAvailability({required bool nextWeek}) async {
    var shifts = <String, dynamic>{};
    try { shifts = jsonDecode(_settings['turnos_configurados'] ?? '{}') as Map<String, dynamic>; } catch (_) {}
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
~~~

## Importación masiva de contactos

El botón junto a Agregar clienta confirma antes de importar. Se leen nombre y teléfono; se omiten los contactos sin número y los teléfonos ya existentes. Ocho dígitos sin prefijo reciben +53; se preservan prefijos internacionales reconocidos. Android deduplica contactos por dígitos.

~~~dart
  String _countryAndLocal(String input) {
    final value = input.trim().replaceAll(RegExp(r'[\s().-]'), '');
    if (value.startsWith('+')) { final match = RegExp(r'^(\+593|\+351|\+352|\+353|\+354|\+355|\+356|\+357|\+358|\+359|\+370|\+371|\+372|\+373|\+374|\+375|\+376|\+377|\+378|\+380|\+381|\+382|\+383|\+385|\+386|\+387|\+389|\+420|\+421|\+423|\+500|\+501|\+502|\+503|\+504|\+505|\+506|\+507|\+508|\+509|\+590|\+591|\+592|\+593|\+594|\+595|\+596|\+597|\+598|\+599|\+670|\+672|\+673|\+674|\+675|\+676|\+677|\+678|\+679|\+680|\+681|\+682|\+683|\+685|\+686|\+687|\+688|\+689|\+690|\+691|\+692|\+850|\+852|\+853|\+855|\+856|\+870|\+880|\+886|\+960|\+961|\+962|\+963|\+964|\+965|\+966|\+967|\+968|\+970|\+971|\+972|\+973|\+974|\+975|\+976|\+977|\+992|\+993|\+994|\+995|\+996|\+998|\+1|\+7|\+20|\+27|\+30|\+31|\+32|\+33|\+34|\+36|\+39|\+40|\+41|\+43|\+44|\+45|\+46|\+47|\+48|\+49|\+51|\+52|\+53|\+54|\+55|\+56|\+57|\+58|\+60|\+61|\+62|\+63|\+64|\+65|\+66|\+81|\+82|\+84|\+86|\+90|\+91|\+92|\+93|\+94|\+95|\+98|\+211|\+212|\+213|\+216|\+218|\+220|\+221|\+222|\+223|\+224|\+225|\+226|\+227|\+228|\+229|\+230|\+231|\+232|\+233|\+234|\+235|\+236|\+237|\+238|\+239|\+240|\+241|\+242|\+243|\+244|\+245|\+246|\+248|\+249|\+250|\+251|\+252|\+253|\+254|\+255|\+256|\+257|\+258|\+260|\+261|\+262|\+263|\+264|\+265|\+266|\+267|\+268|\+269|\+290|\+291|\+297|\+298|\+299|\+350|\+351|\+352|\+353|\+354|\+355|\+356|\+357|\+358|\+359)(.*)$').firstMatch(value); if (match != null) return '${match.group(1)}|${match.group(2)}'; }
    if (value.startsWith('00')) { final match = RegExp(r'^00(593|351|352|353|354|355|356|357|358|359|370|371|372|373|374|375|376|377|378|380|381|382|383|385|386|387|389|420|421|423|500|501|502|503|504|505|506|507|508|509|590|591|592|593|594|595|596|597|598|599|670|672|673|674|675|676|677|678|679|680|681|682|683|685|686|687|688|689|690|691|692|850|852|853|855|856|870|880|886|960|961|962|963|964|965|966|967|968|970|971|972|973|974|975|976|977|992|993|994|995|996|998|1|7|20|27|30|31|32|33|34|36|39|40|41|43|44|45|46|47|48|49|51|52|53|54|55|56|57|58|60|61|62|63|64|65|66|81|82|84|86|90|91|92|93|94|95|98|211|212|213|216|218|220|221|222|223|224|225|226|227|228|229|230|231|232|233|234|235|236|237|238|239|240|241|242|243|244|245|246|248|249|250|251|252|253|254|255|256|257|258|260|261|262|263|264|265|266|267|268|269|290|291|297|298|299|350|351|352|353|354|355|356|357|358|359)(.*)$').firstMatch(value); if (match != null) return '+${match.group(1)}|${match.group(2)}'; }
    return '+53|${value.replaceAll(RegExp(r'[^0-9]'), '')}';
  }

  Future<void> _importContacts() async {
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Importar contactos'),
      content: const Text('¿Está seguro que desea importar todos los contactos a la aplicación? Se omitirán los contactos sin teléfono y los que ya estén registrados.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Aceptar'))],
    ));
    if (confirmed != true) return;
    try {
      final rows = await const MethodChannel('elproximo/native').invokeListMethod<dynamic>('contacts.importAll') ?? [];
      var added = 0;
      for (final item in rows) {
        if (item is! Map) continue;
        final name = (item['name'] as String? ?? '').trim(); final phone = (item['phone'] as String? ?? '').trim();
        if (name.isEmpty || phone.isEmpty) continue;
        final split = _countryAndLocal(phone).split('|'); final country = split[0]; final local = split.length > 1 ? split[1] : '';
        final full = '$country$local';
        if (local.isEmpty || await widget.db.isPhoneDuplicate(full)) continue;
        await widget.db.saveClient(nombre: name, telefono: full, codigoPais: country, telefonoLocal: local);
        added++;
      }
      await widget.controller.refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Se importaron $added contactos.')));
    } on PlatformException catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message ?? 'No se pudieron importar los contactos.'))); }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final accent = controller.accent;
    return DataLoader<List<Client>>(
      load: widget.db.getClients,
      reloadKey: widget.dataVersion,
      builder: (context, all) {
        final inactiveCount = all.where((client) => !client.active).length;
        final query = normalizeSearch(_search);
        final clients = all
            .where((client) => _showInactive || client.active)
            .where((client) => query.isEmpty || normalizeSearch('${client.name} ${client.phone ?? ''}').contains(query))
            .toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionHeader('Clientes', subtitle: 'Ficha, contacto e historial de citas', trailing: Wrap(spacing: 6, children: [OutlinedButton.icon(onPressed: _importContacts, icon: const Icon(Icons.contacts_outlined), label: const Text('Importar contactos')), primaryButton('Agregar clienta', controller.openClientForm)])),
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), labelText: 'Buscar por nombre o teléfono', hintText: 'Admite tildes y mayúsculas diferentes'),
            onChanged: (value) => setState(() => _search = value),
          ),
          if (inactiveCount > 0) ...[
            const SizedBox(height: 8),
            FilterChip(
              label: Text('Mostrar archivadas ($inactiveCount)'),
              selected: _showInactive,
              onSelected: (value) => setState(() => _showInactive = value),
            ),
          ],
          const SizedBox(height: 12),
          Expanded(child: clients.isEmpty
              ? EmptyState(query.isEmpty ? 'Todavía no hay clientas' : 'No se encontraron coincidencias',
                  action: query.isEmpty ? primaryButton('Agregar clienta', controller.openClientForm) : null)
              : ListView.separated(
                  itemCount: clients.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final client = clients[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                      leading: CircleAvatar(backgroundColor: accent.withValues(alpha: 0.12), foregroundColor: accent, child: Text(client.initial)),
                      title: Text(client.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(client.hasPhone ? client.phone! : 'Sin teléfono'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (!client.active) const Chip(label: Text('Archivada')),
                        const Icon(Icons.chevron_right_rounded),
                      ]),
                      onTap: () => controller.openClientDetail(client.id),
                    );
                  },
                )),
        ]);
      },
    );
  }
}
~~~

~~~kotlin
    private fun readContacts(): List<Map<String, String>> {
        val uri: Uri = ContactsContract.CommonDataKinds.Phone.CONTENT_URI
        val out = linkedMapOf<String, Map<String, String>>()
        val cursor: Cursor? = contentResolver.query(uri, arrayOf(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME, ContactsContract.CommonDataKinds.Phone.NUMBER), null, null, "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} COLLATE NOCASE ASC")
        cursor?.use { while (it.moveToNext()) {
            val name = it.getString(0)?.trim().orEmpty(); val phone = it.getString(1)?.trim().orEmpty()
            val digits = phone.filter(Char::isDigit)
            if (name.isNotEmpty() && digits.isNotEmpty()) out.putIfAbsent(digits, mapOf("name" to name, "phone" to phone))
        } }
        return out.values.toList()
    }
}
~~~

## Políticas del negocio

Catálogo ofrece Políticas del negocio junto a Agregar. El texto se guarda en `politica_negocio`, se edita cuantas veces se necesite y se comparte con el selector nativo Android mediante ACTION_SEND.

~~~dart
  Future<void> _openPolicies(BuildContext context) async {
    final settings = await db.getSettings();
    final editor = TextEditingController(text: settings['politica_negocio'] ?? '');
    if (!context.mounted) { editor.dispose(); return; }
    await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Políticas del negocio'),
      content: SizedBox(width: 500, child: TextField(controller: editor, minLines: 8, maxLines: 14, textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Escribe aquí las políticas de tu negocio', alignLabelWithHint: true, border: OutlineInputBorder()))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cerrar')),
        OutlinedButton.icon(onPressed: () async {
          if (editor.text.trim().isEmpty) return;
          await db.saveSettings({'politica_negocio': editor.text.trim()});
          try { await const MethodChannel('elproximo/native').invokeMethod<bool>('shareText', {'text': editor.text.trim()}); }
          catch (_) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo abrir el menú para compartir.'))); }
        }, icon: const Icon(Icons.share_outlined), label: const Text('Compartir')),
        FilledButton(onPressed: () async { await db.saveSettings({'politica_negocio': editor.text.trim()}); if (context.mounted) Navigator.pop(dialogContext); }, child: const Text('Guardar')),
      ],
    ));
    editor.dispose();
  }

~~~

## Eliminar clientas con historial

Primero se marca eliminada = 1 por cinco segundos para permitir Deshacer. Al consolidar, si existen citas, queda como eliminada = 2: sale del listado, conserva nombre y fila histórica. Si no hay citas se elimina físicamente. Las consultas cargan el marcador y las pantallas muestran el nombre histórico gris.

~~~dart
  Future<void> hideClient(int id) async {
    final db = await database;
    await db.update('clientas', {'eliminada': 1}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> restoreClient(int id) async {
    final db = await database;
    await db.update('clientas', {'eliminada': 0}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> finalizeClientDelete(int id) async {
    final db = await database;
    // Preserve the client row whenever a historical appointment still references it.
    final hasHistory = await clientHasAppointments(id);
    if (hasHistory) {
      await db.update('clientas', {'eliminada': 2, 'activa': 0, 'notificar_whatsapp': 0, 'notificar_sms': 0}, where: 'id = ?', whereArgs: [id]);
    } else {
      await db.delete('clientas', where: 'id = ? AND eliminada = 1', whereArgs: [id]);
    }
  }

  // ---------------------------------------------------------------------------
  // Catálogo

  Future<List<Service>> getServices({bool activeOnly = false}) async {
    final db = await database;
    final rows = await db.query('servicios',
        where: activeOnly ? 'activo = 1 AND eliminado = 0' : 'eliminado = 0',
        orderBy: 'nombre_normalizado COLLATE NOCASE ASC, nombre COLLATE NOCASE ASC');
    return rows.map(Service.fromRow).toList();
  }

  Future<Service?> getService(int id) async {
    final db = await database;
    final rows = await db.query('servicios', where: 'id = ? AND eliminado = 0', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Service.fromRow(rows.first);
  }

  Future<bool> hasActiveServices() async {
    final db = await database;
    final rows = await db.query('servicios', columns: ['id'], where: 'activo = 1 AND eliminado = 0', limit: 1);
    return rows.isNotEmpty;
  }

  Future<int> saveService({int? id, required String nombre, required double precio, bool? activo}) async {
    final db = await database;
    final data = <String, Object?>{'nombre': nombre.trim(), 'nombre_normalizado': normalizeSearch(nombre), 'precio': precio};
    if (activo != null) data['activo'] = activo ? 1 : 0;
    if (id == null) return db.insert('servicios', data);
    await db.update('servicios', data, where: 'id = ? AND eliminado = 0', whereArgs: [id]);
    return id;
  }

  Future<bool> isServiceNameDuplicate(String nombre, {int? excludingId}) async {
    final db = await database;
    final rows = await db.query('servicios',
      where: 'nombre_normalizado = ?${excludingId == null ? '' : ' AND id != ?'}',
      whereArgs: [normalizeSearch(nombre), ?excludingId], limit: 1);
    return rows.isNotEmpty;
  }

  Future<void> setServiceActive(int id, bool active) async {
    final db = await database;
    await db.update('servicios', {'activo': active ? 1 : 0}, where: 'id = ? AND eliminado = 0', whereArgs: [id]);
  }

  /// Comprueba referencias en citas programadas, pendientes, cerradas e históricas.
  Future<bool> serviceHasAppointments(int id) async {
    final db = await database;
    final count = Sqflite.firstIntValue(await db.rawQuery(
      'SELECT COUNT(*) FROM cita_servicios cs JOIN citas c ON c.id = cs.cita_id WHERE cs.servicio_id = ?', [id])) ?? 0;
    return count > 0;
  }

  Future<void> hideService(int id) async {
    final db = await database;
    await db.update('servicios', {'eliminado': 1}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> restoreService(int id) async {
    final db = await database;
    await db.update('servicios', {'eliminado': 0}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> finalizeServiceDelete(int id) async {
    final db = await database;
    if (await serviceHasAppointments(id)) {
      await db.update('servicios', {'eliminado': 0, 'activo': 0}, where: 'id = ?', whereArgs: [id]);
      return;
    }
    await db.delete('servicios', where: 'id = ? AND eliminado = 1', whereArgs: [id]);
  }

  // ---------------------------------------------------------------------------
  // Citas: lectura

  static final _openStatuses = AppointmentStatus.values.where((status) => status.isOpen).toList();
  static final _closedStatuses = AppointmentStatus.values.where((status) => status.isClosed).toList();

  static String _placeholders(int count) => List.filled(count, '?').join(', ');

  Future<List<Appointment>> _appointmentRows({
    String where = 'a.oculto = 0',
    List<Object?> args = const [],
    String orderBy = 'a.fecha_hora ASC',
    int? limit,
    int? offset,
  }) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT a.*, c.nombre AS clienta_nombre, c.telefono AS clienta_telefono, c.eliminada AS clienta_eliminada,
        GROUP_CONCAT(cs.nombre_snapshot, ' · ') AS servicios_text
      FROM citas a
      JOIN clientas c ON c.id = a.clienta_id
      LEFT JOIN cita_servicios cs ON cs.cita_id = a.id
      WHERE $where
      GROUP BY a.id
      ORDER BY $orderBy
      ${limit == null ? '' : 'LIMIT $limit'}
      ${offset == null ? '' : 'OFFSET $offset'}
    ''', args);
    return rows.map(Appointment.fromRow).toList();
  }

  Future<List<Appointment>> getAppointmentsByClient(int clientId, {int limit = 10}) =>
      _appointmentRows(where: 'a.oculto = 0 AND a.clienta_id = ?', args: [clientId],
          orderBy: 'a.fecha_hora DESC, a.id DESC', limit: limit);

  /// Próxima cita programada de una clienta, para preparar el aviso por WhatsApp.
  Future<Appointment?> getNextScheduledAppointment(int clientId, DateTime after) async {
    final rows = await _appointmentRows(
        where: 'a.oculto = 0 AND a.clienta_id = ? AND a.estado = ? AND a.fecha_hora > ?',
        args: [clientId, AppointmentStatus.programada.dbValue, _sqlDate(after)],
        limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<Appointment?> getAppointment(int id) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT a.*, c.nombre AS clienta_nombre, c.telefono AS clienta_telefono, c.eliminada AS clienta_eliminada
      FROM citas a JOIN clientas c ON c.id = a.clienta_id
      WHERE a.oculto = 0 AND a.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    return Appointment.fromRow(rows.first, services: await getAppointmentServices(id));
  }

  Future<List<AppointmentService>> getAppointmentServices(int appointmentId) async {
    final db = await database;
    final rows = await db.query('cita_servicios', where: 'cita_id = ?', whereArgs: [appointmentId], orderBy: 'id ASC');
    return rows.map(AppointmentService.fromRow).toList();
  }

  /// Citas Programadas y Pendientes de cerrar (las que aún requieren acción).
  Future<List<Appointment>> getOpenAppointments() => _appointmentRows(
        where: 'a.oculto = 0 AND a.estado IN (${_placeholders(_openStatuses.length)})',
        args: AppointmentStatus.dbValues(_openStatuses),
      );

  /// Historial paginado, de la cerrada más reciente a la más antigua.
  Future<List<Appointment>> getClosedAppointments({int limit = 50, int offset = 0}) => _appointmentRows(
        where: 'a.oculto = 0 AND a.estado IN (${_placeholders(_closedStatuses.length)})',
        args: AppointmentStatus.dbValues(_closedStatuses),
        orderBy: 'COALESCE(a.cerrada_en, a.fecha_hora) DESC, a.id DESC',
        limit: limit,
        offset: offset,
      );

  Future<List<Appointment>> getAppointmentsBetween(DateTime start, DateTime end) =>
      _appointmentRows(where: 'a.oculto = 0 AND a.fecha_hora >= ? AND a.fecha_hora < ?',
          args: [_sqlDate(start), _sqlDate(end)]);

  /// Citas Programadas futuras, en orden, para programar recordatorios.
  Future<List<Appointment>> getScheduledAppointmentsAfter(DateTime from, {int limit = 50}) => _appointmentRows(
        where: 'a.oculto = 0 AND a.estado = ? AND a.fecha_hora > ?',
        args: [AppointmentStatus.programada.dbValue, _sqlDate(from)],
        limit: limit,
      );

  /// Citas abiertas a menos de [window] de [dateTime], para avisar de solapamientos.
  Future<List<Appointment>> getOpenAppointmentsNear(DateTime dateTime,
      {Duration window = const Duration(minutes: 60), int? excludingId}) {
    return _appointmentRows(
      where: 'a.oculto = 0 AND a.estado IN (${_placeholders(_openStatuses.length)}) '
          'AND a.fecha_hora > ? AND a.fecha_hora < ?${excludingId == null ? '' : ' AND a.id != ?'}',
      args: [
        ...AppointmentStatus.dbValues(_openStatuses),
        _sqlDate(dateTime.subtract(window)),
        _sqlDate(dateTime.add(window)),
        ?excludingId,
      ],
    );
  }

  /// Cuenta las citas entre [start] y [end] (sin incluir [end]) que no estén canceladas ni marcadas como No asistió.
  Future<int> countActiveAppointmentsBetween(DateTime start, DateTime end) async {
    final db = await database;
    return Sqflite.firstIntValue(await db.rawQuery(
          'SELECT COUNT(*) FROM citas WHERE oculto = 0 AND fecha_hora >= ? AND fecha_hora < ? AND estado NOT IN (?, ?)',
          [_sqlDate(start), _sqlDate(end), AppointmentStatus.cancelada.dbValue, AppointmentStatus.noAsistio.dbValue],
        )) ??
        0;
  }

  /// Suma el total de las citas Terminadas cuya fecha de cierre cae en [start, end).
  Future<double> getIncomeBetween(DateTime start, DateTime end) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(precio_total), 0) AS total FROM citas '
      'WHERE oculto = 0 AND estado = ? AND cerrada_en >= ? AND cerrada_en < ?',
      [AppointmentStatus.terminada.dbValue, _sqlDate(start), _sqlDate(end)],
    );
    return (rows.first['total'] as num).toDouble();
  }

  Future<Map<String, int>> getMonthAppointmentCounts(DateTime month) async {
    final db = await database;
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);
    final rows = await db.rawQuery('''
      SELECT substr(fecha_hora, 1, 10) AS dia, COUNT(*) AS total
      FROM citas
      WHERE oculto = 0 AND estado IN (${_placeholders(_openStatuses.length)})
        AND fecha_hora >= ? AND fecha_hora < ?
      GROUP BY substr(fecha_hora, 1, 10)
    ''', [...AppointmentStatus.dbValues(_openStatuses), _sqlDate(start), _sqlDate(end)]);
    return {for (final row in rows) row['dia'] as String: row['total'] as int};
  }

  // ---------------------------------------------------------------------------
  // Citas: escritura

  Future<int> saveAppointment({int? id, required int clientId, required DateTime dateTime,
      required List<int> serviceIds, required double total, String? nota, bool resetStatus = false}) async {
    if (serviceIds.isEmpty) throw ArgumentError('Selecciona al menos un servicio.');
    final db = await database;
    return db.transaction((txn) async {
      final data = <String, Object?>{
        'clienta_id': clientId,
        'fecha_hora': _sqlDate(dateTime),
        'precio_total': total,
        'nota': (nota == null || nota.trim().isEmpty) ? null : nota.trim(),
      };
      var previousServices = const <Map<String, Object?>>[];
      final int appointmentId;
      if (id == null) {
        data['estado'] = AppointmentStatus.programada.dbValue;
        data['creada_en'] = _sqlDate(DateTime.now());
        appointmentId = await txn.insert('citas', data);
      } else {
        if (resetStatus) {
          data['estado'] = AppointmentStatus.programada.dbValue;
          data['cerrada_en'] = null;
        }
        appointmentId = id;
        previousServices = await txn.query('cita_servicios', where: 'cita_id = ?', whereArgs: [id]);
        await txn.update('citas', data, where: 'id = ?', whereArgs: [id]);
        await txn.delete('cita_servicios', where: 'cita_id = ?', whereArgs: [id]);
      }

      // Active services take the current catalog snapshot; an inactive one is only kept
      // if the appointment already had it, reusing its original snapshot.
      for (final serviceId in serviceIds) {
        final serviceRows = await txn.query('servicios', where: 'id = ? AND activo = 1', whereArgs: [serviceId], limit: 1);
        Map<String, Object?>? snapshot;
        if (serviceRows.isNotEmpty) {
          snapshot = {'nombre_snapshot': serviceRows.first['nombre'], 'precio_snapshot': serviceRows.first['precio']};
        } else {
          for (final previous in previousServices) {
            if (previous['servicio_id'] == serviceId) {
              snapshot = {'nombre_snapshot': previous['nombre_snapshot'], 'precio_snapshot': previous['precio_snapshot']};
              break;
            }
          }
        }
        if (snapshot == null) continue;
        await txn.insert('cita_servicios', {'cita_id': appointmentId, 'servicio_id': serviceId, ...snapshot});
      }

      final count = Sqflite.firstIntValue(await txn.rawQuery('SELECT COUNT(*) FROM cita_servicios WHERE cita_id = ?', [appointmentId])) ?? 0;
      if (count == 0) throw StateError('No se pudo guardar la cita: no hay servicios activos seleccionados.');
      return appointmentId;
    });
  }

  Future<void> consolidateStaleDeletes() async {
    final db = await database;
    // Deletions pending when the process was closed become committed on next launch.
    await db.delete('citas', where: 'oculto = 1');
    final hiddenClients = await db.query('clientas', columns: ['id'], where: 'eliminada = 1');
    for (final client in hiddenClients) {
      await finalizeClientDelete(client['id'] as int);
    }
    final hiddenServices = await db.query('servicios', columns: ['id'], where: 'eliminado = 1');
    for (final service in hiddenServices) {
      await finalizeServiceDelete(service['id'] as int);
    }
  }

  /// Pasa a Pendiente de cerrar las citas cuya hora ya llegó. Devuelve cuántas cambiaron.
  Future<int> transitionOverdueAppointments() async {
    final db = await database;
    return db.update('citas', {'estado': AppointmentStatus.pendienteDeCerrar.dbValue},
      where: 'oculto = 0 AND estado = ? AND fecha_hora <= ?',
      whereArgs: [AppointmentStatus.programada.dbValue, _sqlDate(DateTime.now())]);
  }

  Future<void> changeAppointmentStatus(int id, AppointmentStatus status) async {
    final db = await database;
    await db.update('citas', {
      'estado': status.dbValue,
      'cerrada_en': status.isClosed ? _sqlDate(DateTime.now()) : null,
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> restoreAppointmentStatus(int id, {required AppointmentStatus status, DateTime? closedAt}) async {
    final db = await database;
    await db.update('citas', {'estado': status.dbValue, 'cerrada_en': closedAt == null ? null : _sqlDate(closedAt)},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> hideAppointment(int id) async {
    final db = await database;
    await db.update('citas', {'oculto': 1}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> restoreAppointment(int id) async {
    final db = await database;
    await db.update('citas', {'oculto': 0}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> finalizeAppointmentDelete(int id) async {
    final db = await database;
    await db.delete('citas', where: 'id = ? AND oculto = 1', whereArgs: [id]);
  }

  // ---------------------------------------------------------------------------
  // Copia de seguridad

  /// Devuelve el contenido completo de la base. Cierra la conexión antes de leer para que
  /// todo lo pendiente quede escrito en el archivo; se reabre sola en la siguiente consulta.
  Future<Uint8List> exportBackup() async {
    await close();
    return File(await databaseFilePath()).readAsBytes();
  }

  /// Sustituye todos los datos por los de una copia. Antes guarda la base actual como
  /// `manigest_antes_de_importar.db` en la misma carpeta, por si hay que volver atrás.
  Future<void> importBackup(Uint8List bytes) async {
    const header = 'SQLite format 3';
    if (bytes.length < 100 || String.fromCharCodes(bytes.sublist(0, header.length)) != header) {
      throw BackupImportException('El archivo elegido no es una copia de seguridad de ElPróximo!.');
    }
    final directory = await getDatabasesPath();
    final candidatePath = p.join(directory, 'manigest_importacion.db');
    final candidate = File(candidatePath);
    await candidate.writeAsBytes(bytes, flush: true);
    try {
      final check = await openDatabase(candidatePath, readOnly: true, singleInstance: false);
      try {
        final tables = (await check.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
            .map((row) => row['name'] as String)
            .toSet();
        if (!tables.containsAll(_requiredTables)) {
          throw BackupImportException('El archivo elegido no es una copia de seguridad de ElPróximo!.');
        }
        final version = Sqflite.firstIntValue(await check.rawQuery('PRAGMA user_version')) ?? 0;
        if (version > schemaVersion) {
          throw BackupImportException('La copia se creó con una versión más nueva de la app. Actualiza ElPróximo! antes de importarla.');
        }
      } finally {
        await check.close();
      }
    } on BackupImportException {
      await candidate.delete();
      rethrow;
    } on DatabaseException {
      await candidate.delete();
      throw BackupImportException('El archivo está dañado o no es una copia de seguridad de ElPróximo!.');
    }

    await close();
    final currentPath = await databaseFilePath();
    final current = File(currentPath);
    if (await current.exists()) {
      await current.copy(p.join(directory, 'manigest_antes_de_importar.db'));
    }
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final sidecar = File('$currentPath$suffix');
      if (await sidecar.exists()) await sidecar.delete();
    }
    await candidate.rename(currentPath);
    // Reopening runs the migrations, so an older backup gains any missing columns.
    await database;
    await consolidateStaleDeletes();
  }

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening == null) return;
    try {
      await (await opening).close();
    } catch (_) {
      // A failed open leaves nothing to close.
    }
  }
}
~~~

## Actions manual

El workflow usa workflow_dispatch únicamente, así que no compila en cada push. Al ejecutarlo desde Actions analiza, prueba, compila release y publica el artefacto `ElProximo-APK`.

~~~yaml
name: Compilar ElPróximo! (manual)

on:
  workflow_dispatch:
~~~

## Rutas principales

- Ajustes/turnos: `lib/features/settings/settings_page.dart`
- Citas/turnos: `lib/features/appointments/appointment_form_page.dart`
- Disponibilidad: `lib/features/dashboard/dashboard_shell.dart`, `lib/features/agenda/agenda_page.dart`
- Importación: `lib/features/clients/clients_page.dart` y `MainActivity.kt`
- Políticas: `lib/features/catalog/catalog_page.dart`
- Historial eliminado: `lib/data/app_database.dart`, modelo y pantallas de cita
- Workflow: `.github/workflows/flutter.yml`
