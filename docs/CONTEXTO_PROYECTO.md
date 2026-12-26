# Contexto del proyecto ElProximo

## Propósito de este documento

Este documento reúne el contexto funcional y técnico del repositorio para que una persona que se incorpore al trabajo pueda entender qué producto contiene, cómo se organiza y dónde buscar cada comportamiento. Se basa en el código de `main`, el README, la especificación y las decisiones técnicas existentes. Cuando una especificación histórica difiere de la implementación actual, se describe aquí la implementación actual.

## Qué es ElProximo

ElProximo es el repositorio de una aplicación móvil Android llamada **ElPróximo!**, orientada a la gestión diaria de un negocio pequeño de uñas o manicura. La aplicación está escrita en Flutter y Dart, presenta la interfaz en español y funciona principalmente sin conexión. Está pensada para una sola dueña o encargada, sin inicio de sesión, cuentas, backend ni sincronización en la nube.

Su objetivo es reunir en el teléfono la información práctica del negocio: clientas, servicios del catálogo, citas, agenda, estado de cada cita, ingresos calculados a partir de citas terminadas, mensajes preparados para WhatsApp o SMS, recordatorios locales y copias de seguridad de los datos.

El nombre del repositorio es ElProximo, mientras que el producto y el paquete se identifican en el código como ElPróximo! / `manigest`. El ID de Android configurado es `com.example.manigest`; cambiarlo puede hacer que Android considere la aplicación como otra app y que la instalación existente no se actualice sobre los datos anteriores.

## Alcance y límites

- La gestión principal y persistencia de datos ocurren localmente en SQLite, dentro del dispositivo.
- No hay servicio remoto ni sincronización multi-dispositivo.
- Abrir WhatsApp o SMS prepara un texto y deriva al usuario a la aplicación del sistema. La dueña revisa y confirma el envío; ElPróximo! no puede confirmar envío, entrega o lectura.
- Las notificaciones de recordatorio son locales y se implementan para Android. El sistema operativo puede retrasarlas.
- Las copias de seguridad exportan el archivo de base de datos; deben guardarse fuera del teléfono para proteger los datos ante pérdida o desinstalación.
- La documentación funcional original describe ideas de distintas etapas. Para el estado vigente, contrastar siempre con `lib/` y `docs/DECISIONES_TECNICAS.md`.

## Funciones principales

### Inicio y resumen

La pantalla principal muestra información del día, acceso a las citas de hoy y herramientas para entrar rápidamente a los flujos comunes. Incluye un resumen de citas e ingresos por periodos Hoy, Semanal y Mensual. Los ingresos consideran las citas terminadas y el precio total registrado en cada una; no son una contabilidad completa ni incluyen egresos.

### Agenda

La agenda permite consultar el calendario y abrir las citas del día seleccionado. Los accesos desde Inicio pueden posicionarla en una fecha concreta, como mañana. Las vistas de agenda y listas consultan la base de datos local.

### Citas

Las citas se crean y editan con clienta, fecha y hora, uno o varios servicios, total y notas. El total puede editarse aunque se calcule inicialmente desde los precios del catálogo. Los estados centrales son Programada, Pendiente de cerrar, Terminada, Cancelada y No asistió.

Cuando llega la hora de inicio, las citas programadas pasan a Pendiente de cerrar al inicializar la aplicación y mediante una revisión periódica mientras está abierta. La dueña puede terminar, cancelar, marcar ausencia, reprogramar o eliminar. Las pantallas de detalle e historial conservan acceso a la información de la cita.

### Clientas

Cada ficha almacena nombre, teléfono y datos auxiliares disponibles en el formulario. Desde la ficha se puede consultar su historial reciente, agendar una cita, llamar o preparar una notificación si tiene teléfono.

Para proteger las relaciones históricas, una clienta con citas no se borra físicamente. Al eliminarla, la fila queda marcada (`eliminada = 2`): desaparece de la lista y no se puede reactivar, pero sus citas pasadas siguen en el historial con el nombre en gris. Sus citas Programadas se cancelan en ese mismo momento, para que no ocupen turnos ni disparen recordatorios, y en esas citas ya no se ofrece editar, notificar, llamar ni reprogramar. Una clienta sin citas se borra de verdad al vencer el Deshacer. Las clientas desactivadas desde Editar (activa = 0) siguen existiendo como archivadas y se ven con «Mostrar archivadas».

Al crear una clienta se puede elegir un contacto del teléfono sin dar permiso de contactos (el selector de Android da acceso solo al elegido). *Importar contactos* sí pide el permiso y lee la agenda en segundo plano. Los prefijos de país se separan con `lib/utils/phone_codes.dart`.

### Catálogo de servicios

El catálogo permite crear y editar servicios, sus precios y su disponibilidad para nuevas citas. Los servicios que ya se usaron en citas se conservan para el historial; se pueden mover a inactivos para que no estén disponibles en nuevas citas. Las citas guardan una copia del nombre y precio del servicio (snapshot), de modo que modificar el catálogo no reescriba la información histórica.

### Mensajes y contacto

El producto puede preparar textos de cita y catálogo para WhatsApp. El mensaje se puede revisar o editar antes de pasar a la aplicación externa. También hay apertura del marcador telefónico y preparación de SMS desde los flujos que lo ofrecen. Estas funciones dependen de que Android pueda abrir una aplicación o URL compatible.

### Recordatorios

La preferencia de recordatorio indica cuánto antes avisar (por ejemplo, 30 minutos, 1 hora, 2 horas o 1 día). El servicio local vuelve a sincronizar las notificaciones usando las próximas citas programadas. El comportamiento está limitado a Android y puede estar condicionado por los permisos de notificación y las políticas de alarmas del sistema.

### Ajustes y copias

Los ajustes guardan preferencias de la aplicación, como datos de personalización y recordatorios. La aplicación ofrece guardar y restaurar una copia SQLite. La restauración valida que el archivo sea una base SQLite compatible y conserva una copia previa antes de reemplazar los datos actuales. Las acciones pendientes de Deshacer no sobreviven a cerrar el proceso ni se conservan al restaurar otra base.

### Confirmación y Deshacer

Algunas eliminaciones y cambios de estado requieren confirmación. Varias operaciones se pueden deshacer durante cinco segundos; al vencer el intervalo, se consolidan. El mecanismo vive en memoria, así que terminar el proceso durante ese intervalo consolida la operación.

## Flujo general de navegación

`DashboardShell` es el contenedor principal. Muestra una barra inferior fija con las seis secciones (Inicio, Agenda, Citas, Clientes, Catálogo y Ajustes); cambiar de sección vacía la pila de pantallas internas. El botón Atrás de Android cierra primero las pantallas internas, después vuelve a Inicio, y solo desde Inicio sale de la app. Administra las secciones de navegación, una pila de pantallas internas (formularios, detalles e historial), el regreso de Android, refresco de datos y acciones compartidas. Las pantallas reciben un `ShellController` para pedir navegación y operaciones comunes al contenedor.

Después de cambios de datos, el shell actualiza una versión interna (`dataVersion`). Los widgets compartidos de carga de datos pueden volver a consultar SQLite cuando esa versión cambia, evitando una consulta nueva en cada redibujado normal.

Al iniciar, el shell consolida eliminaciones temporales vencidas, actualiza citas vencidas a Pendiente de cerrar, carga ajustes y sincroniza recordatorios cuando la plataforma lo admite.

## Arquitectura y estructura

La aplicación usa una arquitectura por funcionalidades y responsabilidades:

| Ruta | Responsabilidad |
|---|---|
| `lib/main.dart` | Arranque, tema y composición de la aplicación. |
| `lib/app_version.dart` | Versión visible utilizada por la app; debe mantenerse alineada con `pubspec.yaml`. |
| `lib/core/theme/` | Colores compartidos. |
| `lib/core/widgets/` | Componentes comunes de carga, presentación y selector de hora de 12 h (`time_picker_12h.dart`). |
| `lib/data/app_database.dart` | SQLite: creación y evolución del esquema, operaciones, consultas, integridad y respaldo/restauración. |
| `lib/models/` | Modelos de clienta, servicio, cita y estado de cita. |
| `lib/services/whatsapp_service.dart` | Construcción y apertura de enlaces WhatsApp, SMS y teléfono. |
| `lib/services/reminder_service.dart` | Permisos y programación de notificaciones locales Android. |
| `lib/utils/` | Formateo de fechas, periodos de ingresos, normalización de texto, prefijos de país (`phone_codes.dart`) y turnos fijos (`shift_schedule.dart`). |
| `lib/features/dashboard/` | Shell, rutas internas, navegación y controlador compartido. |
| `lib/features/home/` | Inicio y resumen. |
| `lib/features/agenda/` | Calendario y lista por día. |
| `lib/features/appointments/` | Listados, historial, formulario y detalle de citas. |
| `lib/features/clients/` | Lista, formulario y ficha de clientas. |
| `lib/features/catalog/` | Catálogo y formulario de servicios. |
| `lib/features/messages/` | Vista previa del mensaje preparado. |
| `lib/features/settings/` | Ajustes, recordatorios y gestión de copias. |
| `test/` | Pruebas de base de datos, utilidades, versión y regresión de interfaz. |
| `android/` | Proyecto nativo Android, manifiesto, configuración Gradle y recursos. `MainActivity.kt` expone el canal `elproximo/native` (elegir e importar contactos, compartir texto). |
| `.github/workflows/flutter.yml` | Flujo de integración/compilación y distribución Android. |
| `docs/` | Especificación funcional histórica, decisiones técnicas, enmiendas y pruebas manuales. |

## Datos y consistencia

SQLite es la fuente de verdad de la app. `AppDatabase` concentra las consultas y cambios para que las pantallas trabajen con modelos Dart. La base tiene versión de esquema y una rutina de aseguramiento que crea tablas faltantes y agrega columnas necesarias para instalaciones existentes.

Principios importantes al cambiar datos:

1. No cambiar los valores persistidos de `AppointmentStatus.dbValue` sin una migración compatible.
2. Mantener las claves foráneas y snapshots de servicios en citas.
3. No borrar clientas ni servicios de forma que se pierda el historial que depende de ellos.
4. Centralizar operaciones SQLite en `AppDatabase`, evitando que una pantalla implemente SQL de manera aislada.
5. Tras una operación que cambia datos, refrescar a través del controlador del shell para actualizar pantallas y recordatorios.
6. Al restaurar una base, descartar los Deshacer anteriores porque apuntarían a filas de otra base.

## Tecnologías y dependencias relevantes

El proyecto es Flutter/Dart. Entre las dependencias principales están:

- `sqflite`: persistencia SQLite. `sqflite_common_ffi` es solo dependencia de desarrollo, para probar la base sin teléfono; no hay versión de escritorio.
- `flutter_local_notifications` y `timezone`: avisos locales.
- `url_launcher`: apertura de WhatsApp, SMS y marcador.
- `intl`: formato y localización de fechas.
- `file_picker`: selección de archivos para operaciones de copia y restauración.

La versión y restricciones actuales se definen en `pubspec.yaml`; el README documenta la versión usada por CI. El repositorio incluye configuración Android pero no una carpeta iOS, por lo que el producto publicado se orienta a Android.

## Desarrollo y validación

Para trabajar localmente se necesita Flutter, Dart y Android SDK si se desea compilar o ejecutar en dispositivo. El flujo documentado es:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

También se puede generar un APK de depuración con `flutter build apk --debug`. Las pruebas automatizadas usan SQLite de escritorio mediante FFI para probar persistencia sin requerir un teléfono.

El workflow de GitHub Actions es manual (se lanza desde la pestaña Actions): analiza, prueba, compila y, en `main`, publica una Release con `ElProximo.apk`. El enlace fijo es https://github.com/MomoSad26/ElProximo/releases/latest/download/ElProximo.apk. La publicación de APK firmado depende de los secretos de firma configurados en GitHub. Si se usa una clave distinta entre versiones, Android no instalará el APK como actualización de la app existente; antes de desinstalar, exportar una copia de la base.

### Última validación verificada

El 26 de diciembre de 2026, el workflow manual **#95** se ejecutó correctamente en `main` sobre el commit `cdd303c`: pasaron `flutter analyze` y `flutter test`, y se compiló el APK firmado. La Release publicada es `v1.5.1-95`, con el archivo `ElProximo.apk`.

La prueba del selector de minutos usa `scrollUntilVisible` para llegar a opciones fuera de la ventana del diálogo; el `ListView.builder` no construye las opciones que siguen fuera de pantalla.

## Guía rápida para futuras tareas

- Para una pantalla o comportamiento visible, comenzar por `lib/features/<área>/`.
- Para navegación o acciones compartidas, revisar `dashboard_shell.dart`, `panel_route.dart` y `shell_controller.dart`.
- Para persistencia, migraciones, reportes, estados o respaldos, revisar `lib/data/app_database.dart`.
- Para reglas puras de fecha, texto o ingresos, revisar `lib/utils/` y sus pruebas.
- Para no romper decisiones existentes, consultar `docs/DECISIONES_TECNICAS.md`.
- Para comprobar el contrato esperado de un flujo, consultar la especificación y enmiendas de `docs/`, confirmando los detalles contra el código vigente.

## Documentos relacionados

- [README del repositorio](../README.md): descripción breve, desarrollo y publicación.
- [Decisiones técnicas y límites conocidos](DECISIONES_TECNICAS.md): invariantes de arquitectura y comportamiento.
- [Especificación funcional](ESPECIFICACION_FUNCIONAL_V1_0.md): requisitos y diseño inicial.
- [Pruebas manuales](PRUEBAS_MANUALES.md): recorrido manual de regresión.
- [CHANGELOG](../CHANGELOG.md): cambios por versión.


## Actualizaciones funcionales integradas

- **Turnos fijos**: se configuran por día de la semana en Ajustes, con el mismo selector de hora de 12 h que las citas (sin reloj), y se guardan como JSON en el ajuste `turnos_configurados`. La lectura, el turno más cercano y los días a compartir están en `lib/utils/shift_schedule.dart`. Al agendar se puede elegir un turno libre o introducir la hora manualmente. Una cita manual a 60 minutos o menos de un turno ofrece convertirla a la hora exacta del turno; si se conserva la hora manual, el turno queda ocupado. Solo citas en estado Programada ocupan turnos.
- **Disponibilidad compartida**: Agenda permite preparar un texto editable en la vista previa habitual y abrir WhatsApp para elegir destinatario. La semana actual comienza hoy y llega hasta el domingo; los turnos de hoy se publican solo si faltan al menos seis horas. La próxima semana comprende lunes a domingo. Los días se calculan por calendario, no sumando 24 h, para que el cambio de horario no desplace la semana. Los turnos ocupados se marcan como `*Reservado*` para el formato de negrita de WhatsApp.
- **Contactos**: se puede importar masivamente contactos con teléfono, omitiendo los números ya registrados; también se puede elegir un contacto al crear una clienta. Ocho dígitos sin prefijo se interpretan como número cubano (+53).
- **Políticas**: el Catálogo guarda localmente un texto editable y lo comparte con el menú nativo de Android.
- **Clientas eliminadas**: dejan de aparecer en la lista; sus citas pasadas y su nombre se conservan en gris, y sus citas programadas se cancelan.
