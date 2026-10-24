import 'package:flutter/material.dart';

/// Carga datos una sola vez y solo vuelve a consultar cuando cambia [reloadKey].
///
/// Sustituye a `FutureBuilder(future: db.algo())` dentro de `build`, que lanzaba una
/// consulta nueva en cada redibujado (cada tecla, cada aviso de Deshacer, cada pantalla apilada).
/// Mientras recarga sigue mostrando los datos anteriores para evitar parpadeos.
class DataLoader<T> extends StatefulWidget {
  const DataLoader({super.key, required this.load, required this.reloadKey, required this.builder});

  final Future<T> Function() load;
  final Object? reloadKey;
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<DataLoader<T>> createState() => _DataLoaderState<T>();
}

class _DataLoaderState<T> extends State<DataLoader<T>> {
  late Future<T> _future = widget.load();

  @override
  void didUpdateWidget(covariant DataLoader<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadKey != widget.reloadKey) _future = widget.load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('No se pudieron cargar los datos: ${snapshot.error}', textAlign: TextAlign.center));
          }
          if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return widget.builder(context, snapshot.data as T);
        },
      );
}
