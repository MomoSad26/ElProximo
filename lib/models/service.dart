/// Servicio del catálogo (tabla `servicios`).
class Service {
  const Service({required this.id, required this.name, required this.price, this.active = true});

  factory Service.fromRow(Map<String, Object?> row) => Service(
        id: row['id'] as int,
        name: row['nombre'] as String,
        price: (row['precio'] as num).toDouble(),
        active: (row['activo'] as int? ?? 0) == 1,
      );

  final int id;
  final String name;
  final double price;
  final bool active;
}
