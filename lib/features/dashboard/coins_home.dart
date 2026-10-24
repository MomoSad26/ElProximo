import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'panel_route.dart';

/// Pantalla raíz con las seis monedas de sección.
class CoinsHome extends StatelessWidget {
  const CoinsHome({super.key, required this.businessName, required this.onOpen});

  final String businessName;
  final ValueChanged<AppSection> onOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 620 ? 3 : 2;
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 12),
                Container(
                  width: 84, height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.surface,
                    border: Border.all(color: AppColors.gold, width: 1.5),
                    boxShadow: const [BoxShadow(color: Color(0x332EBCD0), blurRadius: 20, spreadRadius: 1)],
                  ),
                  child: const Center(child: Icon(Icons.spa_rounded, size: 43, color: AppColors.gold)),
                ),
                const SizedBox(height: 10),
                Text(
                  businessName,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.lightText),
                ),
                const SizedBox(height: 5),
                const Text('TU ESPACIO DE TRABAJO',
                  style: TextStyle(fontSize: 10, letterSpacing: 2, fontWeight: FontWeight.w700, color: Color(0xFF9EB3C9))),
                const SizedBox(height: 24),
                GridView.count(
                  crossAxisCount: columns,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 10,
                  childAspectRatio: columns == 2 ? 1.22 : 1.48,
                  children: [
                    for (final section in AppSection.values)
                      _CoinMenuButton(
                        key: ValueKey('menu-${section.label}'),
                        label: section.label,
                        icon: section.icon,
                        onTap: () => onOpen(section),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
              ]),
            ),
          ),
        ),
      );
    });
  }
}

class _CoinMenuButton extends StatefulWidget {
  const _CoinMenuButton({super.key, required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_CoinMenuButton> createState() => _CoinMenuButtonState();
}

class _CoinMenuButtonState extends State<_CoinMenuButton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 210),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween<double>(begin: 1, end: 0.90).chain(CurveTween(curve: Curves.easeOut)), weight: 28),
    TweenSequenceItem(tween: Tween<double>(begin: 0.90, end: 1.045).chain(CurveTween(curve: Curves.easeOutBack)), weight: 42),
    TweenSequenceItem(tween: Tween<double>(begin: 1.045, end: 1).chain(CurveTween(curve: Curves.easeOut)), weight: 30),
  ]).animate(_controller);

  Future<void> _select() async {
    if (_controller.isAnimating) return;
    await _controller.forward(from: 0).orCancel;
    if (mounted) widget.onTap();
  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: _scale,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _select,
      child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          width: 82, height: 82,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF1D4965), AppColors.surface]),
            border: Border.all(color: const Color(0xFF6C9DB3), width: 1.4),
            boxShadow: const [BoxShadow(color: Color(0x332EBCD0), blurRadius: 12, offset: Offset(0, 5))],
          ),
          child: Center(child: Icon(widget.icon, size: 34, color: AppColors.turquoise)),
        ),
        const SizedBox(height: 7),
        Text(widget.label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.lightText)),
      ]),
    ),
  );
}
