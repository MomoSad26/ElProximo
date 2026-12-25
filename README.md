# ElPróximo! — Gestión de negocio de uñas

Aplicación Android hecha con Flutter, en español y sin conexión, para gestionar clientas, citas, servicios, agenda, ingresos y mensajes de WhatsApp preparados. Todos los datos se guardan en el teléfono (SQLite).

Descarga directa del último APK: https://github.com/MomoSad26/ElProximo/releases/latest/download/ElProximo.apk
(todas las versiones: https://github.com/MomoSad26/ElProximo/releases)

## Qué incluye

- Navegación inferior fija con seis secciones: Inicio, Agenda, Citas, Clientes, Catálogo y Ajustes. Los subflujos se apilan y **Volver** coincide con el botón Atrás de Android; desde una sección, Atrás vuelve a Inicio y solo desde Inicio sale de la app.
- **Inicio**: citas de hoy, accesos rápidos, resumen semanal e ingresos (Hoy / Semanal / Mensual) de las citas terminadas según su fecha de cierre.
- **Citas**: Programadas, Pendientes por cerrar e Historial paginado. Las citas vencidas pasan solas a Pendiente de cerrar. Al guardar una cita a menos de una hora de otra, la app avisa.
- **Agenda** mensual con el número de citas por día y opciones para compartir los turnos de esta semana o la próxima.
- **Clientes**: ficha editable, selector e importación masiva de contactos del teléfono, código de país (+53 por defecto) y últimas diez citas. Una clienta con historial se elimina de la lista pero sus citas pasadas se conservan con el nombre en gris; sus citas programadas se cancelan.
- **Catálogo**: servicios activos/inactivos, políticas del negocio editables y compartibles, conservación de snapshots históricos; el total de cada cita es editable.
- **Notificaciones**: preferencias separadas para WhatsApp y SMS; ambos canales abren su aplicación nativa con el texto preparado y editable. La dueña confirma el envío.
- **Recordatorios**: notificación en el teléfono antes de cada cita (Ajustes → Recordatorios).
- **Copia de seguridad**: Ajustes → *Guardar copia* / *Restaurar copia*.
- Eliminaciones y cambios de estado con confirmación y **Deshacer durante cinco segundos**.

> ⚠️ Los datos solo existen en el teléfono. Si se desinstala la app, se pierde el teléfono o una actualización obliga a desinstalar (ver *Firma del APK*), se pierden. Guarda copias con regularidad fuera del teléfono.

## Requisitos para desarrollar

- Flutter **3.47.8** (la misma versión que usa CI), con Dart 3.13.
- Android SDK (Android Studio) para compilar o ejecutar en un dispositivo.

## Desarrollo local

```bash
flutter pub get
flutter analyze   # debe terminar sin avisos: CI falla con cualquiera
flutter test
flutter run
```

Las pruebas usan SQLite de escritorio (`sqflite_common_ffi`) y no necesitan dispositivo.

Para un APK de prueba: `flutter build apk --debug` (queda en `build/app/outputs/flutter-apk/`).

## Estructura

```text
.github/workflows/flutter.yml   Análisis, pruebas, APK firmado y Release
android/                        Proyecto Android (applicationId com.example.manigest)
assets/icon/                    Icono de la app
docs/                           Especificación, enmiendas, decisiones técnicas y pruebas manuales
lib/
├── main.dart                   Tema y arranque
├── app_version.dart            Versión visible (debe coincidir con pubspec.yaml)
├── core/                       Colores y widgets compartidos (DataLoader, cabeceras, chips…)
├── data/app_database.dart      Esquema, migraciones, consultas y copia de seguridad
├── models/                     Client, Service, Appointment, AppointmentStatus
├── services/                   WhatsApp y recordatorios
├── utils/                      Fechas, periodos de ingresos y normalización de texto
└── features/
    ├── dashboard/              Shell: pila de ventanas, Deshacer y acciones compartidas
    ├── home/  agenda/  appointments/  clients/  catalog/  settings/  messages/
test/                           Pruebas de base de datos, interfaz y utilidades
```

Las decisiones de diseño y sus límites están en [`docs/DECISIONES_TECNICAS.md`](docs/DECISIONES_TECNICAS.md).

## Publicar una versión

1. Sube `version:` en `pubspec.yaml` **y** `appVersion` en `lib/app_version.dart` (un test falla si no coinciden).
2. Añade la entrada en `CHANGELOG.md`.
3. Haz merge a `main`. El workflow **Compilar APK Android** analiza, prueba, compila un APK firmado y publica la Release `v<versión>-<número de ejecución>` con `ElPróximo!.apk`.

El workflow también se puede lanzar a mano desde la pestaña **Actions** sobre cualquier rama; fuera de `main` compila y sube el artefacto **ElPróximo!-APK**, pero no crea Release.

### Firma del APK

Android solo instala una actualización encima de la anterior si las dos están firmadas con la misma clave. Configura estos cuatro *GitHub Actions Secrets* con tu propia clave:

- `ANDROID_KEYSTORE_BASE64`: archivo JKS codificado en base64.
- `ANDROID_KEYSTORE_PASSWORD`: contraseña del almacén.
- `ANDROID_KEY_ALIAS`: alias de la clave.
- `ANDROID_KEY_PASSWORD`: contraseña de la clave.

Si faltan o no son válidos, el workflow firma con una clave temporal nueva en cada ejecución. Ese APK **no se puede instalar encima** del anterior: habría que desinstalar y se borrarían los datos. Antes de instalar un APK así, guarda una copia de seguridad.

No subas el JKS ni las contraseñas al repositorio (`android/.gitignore` ya los excluye).

## Decisiones deliberadas

- Una clienta con citas no se borra físicamente: queda marcada como eliminada para no romper el historial, y sus citas programadas se cancelan.
- Los Deshacer pendientes viven en memoria; si la app se cierra durante esos cinco segundos, la operación se consolida.
- WhatsApp se abre con el texto para revisión manual. La app no confirma envío ni lectura.
- No incluye PIN, sincronización en la nube, login, multicuenta ni envío automático de WhatsApp.
