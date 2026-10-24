import 'package:flutter/material.dart';

import '../../core/widgets/panel_widgets.dart';
import '../../data/app_database.dart';
import '../../models/appointment.dart';
import '../dashboard/shell_controller.dart';
import 'appointment_list_tile.dart';

/// Historial de citas cerradas, cargado por páginas para no leer toda la tabla.
class AppointmentHistoryPage extends StatefulWidget {
  const AppointmentHistoryPage({super.key, required this.db, required this.controller, required this.dataVersion});

  static const pageSize = 50;

  final AppDatabase db;
  final ShellController controller;
  final int dataVersion;

  @override
  State<AppointmentHistoryPage> createState() => _AppointmentHistoryPageState();
}

class _AppointmentHistoryPageState extends State<AppointmentHistoryPage> {
  final List<Appointment> _items = [];
  bool _loading = true;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant AppointmentHistoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataVersion != widget.dataVersion) _reload();
  }

  /// Reloads as many rows as were already visible, so an Undo does not collapse the list.
  Future<void> _reload() async {
    final count = _items.length < AppointmentHistoryPage.pageSize ? AppointmentHistoryPage.pageSize : _items.length;
    final rows = await widget.db.getClosedAppointments(limit: count + 1);
    if (!mounted) return;
    setState(() {
      _items
        ..clear()
        ..addAll(rows.take(count));
      _hasMore = rows.length > count;
      _loading = false;
    });
  }

  Future<void> _loadMore() async {
    setState(() => _loading = true);
    final rows = await widget.db.getClosedAppointments(limit: AppointmentHistoryPage.pageSize + 1, offset: _items.length);
    if (!mounted) return;
    setState(() {
      _items.addAll(rows.take(AppointmentHistoryPage.pageSize));
      _hasMore = rows.length > AppointmentHistoryPage.pageSize;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader('Historial', onBack: controller.goBack),
        Expanded(
          child: _items.isEmpty
              ? (_loading ? const Center(child: CircularProgressIndicator()) : const EmptyState('Todavía no hay citas en el historial'))
              : ListView.separated(
                  itemCount: _items.length + (_hasMore ? 1 : 0),
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    if (index == _items.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: OutlinedButton.icon(
                            onPressed: _loading ? null : _loadMore,
                            icon: const Icon(Icons.expand_more_rounded),
                            label: Text(_loading ? 'Cargando…' : 'Cargar más'),
                          ),
                        ),
                      );
                    }
                    final appointment = _items[index];
                    return AppointmentListTile(
                      appointment: appointment,
                      accent: controller.accent,
                      currency: controller.currency,
                      onTap: () => controller.openAppointmentDetail(appointment.id),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
