import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Cabecera de las ventanas internas: botón Volver y título.
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, required this.onBack, this.trailing});

  final String title;
  final VoidCallback onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 4, 2, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            OutlinedButton.icon(onPressed: onBack, icon: const Icon(Icons.arrow_back_rounded, size: 18), label: const Text('Volver')),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
          ]),
          if (trailing != null) ...[const SizedBox(height: 8), Align(alignment: Alignment.centerRight, child: trailing)],
        ]),
      );
}

class BodyCard extends StatelessWidget {
  const BodyCard({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: padding, child: child));
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key, this.action, this.icon = Icons.inbox_rounded});

  final String message;
  final Widget? action;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 40, color: const Color(0xFF8399B0)),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.secondaryText)),
            if (action != null) ...[const SizedBox(height: 14), action!],
          ]),
        ),
      );
}

/// Fila «icono · etiqueta · valor» de las fichas de detalle.
class DetailLine extends StatelessWidget {
  const DetailLine({super.key, required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          SizedBox(width: 125, child: Text(label, style: const TextStyle(color: AppColors.secondaryText))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}

Widget primaryButton(String label, VoidCallback onPressed, {IconData icon = Icons.add_rounded}) =>
    FilledButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(label));

/// Título de bloque dentro de una tarjeta.
class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700));
}
