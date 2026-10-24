# Decisiones técnicas y límites conocidos

## Arquitectura

- Flutter y Dart; interfaz en español.
- SQLite mediante `sqflite`; toda la gestión principal ocurre en el dispositivo y no depende de Internet.
- `lib/data/app_database.dart` centraliza esquema, migraciones, índices, consultas, transacciones y copia de seguridad. Devuelve modelos (`lib/models/`), no mapas.
- Los estados de cita son `enum AppointmentStatus`; su `dbValue` es el texto guardado en SQLite (`Programada`, `Pendiente_de_cerrar`…), que no cambia para no romper datos existentes.
- `lib/services/whatsapp_service.dart` abre WhatsApp o su alternativa web con un mensaje ya codificado; no envía mensajes automáticamente.
- `lib/services/reminder_service.dart` programa los recordatorios locales (solo Android).
- La navegación interna se controla con una pila en `DashboardShell`; el `PopScope` usa esa misma pila y el gesto de borde izquierdo llama al mismo retroceso. Las pantallas (`lib/features/<sección>/`) reciben un `ShellController` para navegar y pedir acciones con confirmación y Deshacer.
- Las pantallas cargan datos con `DataLoader`, que solo vuelve a consultar cuando sube `dataVersion` (cada vez que el shell llama a `refresh()` tras un cambio). Así un redibujado no genera consultas.

## Datos e integridad

- Cada servicio de una cita guarda nombre y precio de snapshot. Los cambios futuros del catálogo no alteran el historial.
- Los servicios se desactivan, nunca se eliminan físicamente desde la interfaz.
- Una cita eliminada se marca temporalmente como oculta. Al vencer los cinco segundos, se elimina con sus filas de servicios por la relación `ON DELETE CASCADE`.
- Una clienta sin citas puede eliminarse físicamente al consolidar. Una clienta con citas pasa a inactiva para preservar las claves foráneas y el historial.
- Las operaciones pendientes de Deshacer viven en memoria; cerrar el proceso durante esos cinco segundos consolida la operación. No se pretende ofrecer una cola persistente de deshacer a través de reinicios.

## Migraciones

- `schemaVersion` está en `AppDatabase`. En vez de un paso por versión, `_ensureSchema` crea las tablas que falten y añade las columnas que falten comprobando `PRAGMA table_info`. Así funciona igual para instalaciones nuevas, bases antiguas y copias restauradas de cualquier versión anterior.
- Una columna nueva se añade en el `CREATE TABLE` y en `_ensureColumns`, y se sube `schemaVersion`.

## Copia de seguridad

- La copia es el propio archivo SQLite (`manigest.db`). Se cierra la conexión antes de leerlo para que no quede nada pendiente de escribir.
- Restaurar valida la cabecera SQLite, las tablas obligatorias y que `user_version` no sea más nueva que la app; después guarda la base actual como `manigest_antes_de_importar.db` y reabre, lo que ejecuta las migraciones.
- Los Deshacer pendientes se descartan al restaurar: apuntan a filas de la base anterior.

## Fechas y cambios automáticos

- Se guarda la fecha y hora local del dispositivo.
- Al abrir la app y cada 30 segundos en primer plano, las citas cuya hora ya llegó pasan de `Programada` a `Pendiente_de_cerrar`.
- El temporizador solo redibuja si alguna cita cambió de estado.
- Recordatorios: se usan alarmas inexactas (`inexactAllowWhileIdle`) para no pedir el permiso especial de alarmas exactas; Android puede retrasarlas unos minutos. Se programan para las próximas 50 citas Programadas y se recalculan tras cada cambio de datos. El instante se envía en UTC, así no hace falta conocer el nombre de la zona horaria del teléfono.

## WhatsApp

- Los mensajes se pueden editar antes de abrir WhatsApp.
- La notificación de cita no incluye servicios ni precio.
- Solo usa “mañana” cuando la cita cae exactamente al día calendario siguiente; en otro caso usa fecha completa. Desde la ficha de clienta solo propone citas futuras en estado Programada, para evitar preparar por error un recordatorio de una cita pasada.
- El número se normaliza a dígitos para crear el enlace. La aplicación no confirma envío, entrega o lectura.

## Plataforma y compilación

- La carpeta `android/` forma parte del repositorio. `applicationId` debe seguir siendo `com.example.manigest`: cambiarlo instalaría otra app y la dueña perdería el acceso a sus datos.
- `android/app/build.gradle.kts` firma el release con `android/key.properties` si existe (lo crea el workflow) y, si no, con la clave de depuración. `key.properties` y los `.jks` están en `.gitignore`.
- El workflow usa una versión fija de Flutter; para actualizarla, cambia `version:` en `.github/workflows/flutter.yml` y la versión indicada en el README a la vez.
- No hay carpeta `ios/`: la app solo se distribuye para Android.
