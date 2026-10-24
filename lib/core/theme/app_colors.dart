import 'package:flutter/material.dart';

/// Paleta fija de la app (tema azul marino). El acento lo elige la dueña en Ajustes.
abstract final class AppColors {
  static const navy = Color(0xFF071A2B);
  static const surface = Color(0xFF102A43);
  static const surfaceRaised = Color(0xFF17334E);
  static const surfaceBorder = Color(0xFF36516B);
  static const lightText = Color(0xFFF0F6FF);
  static const mutedText = Color(0xFFB7C9DC);
  static const secondaryText = Color(0xFFC0D0E0);
  static const hintText = Color(0xFFA9BED2);
  static const turquoise = Color(0xFF62DCEB);
  static const gold = Color(0xFFF3C969);
  static const danger = Color(0xFFFF9292);

  /// Texto sobre un fondo del color de acento. Todos los acentos disponibles son claros,
  /// así que el blanco no se lee; se usa el azul marino del fondo.
  static const onAccent = navy;
}
