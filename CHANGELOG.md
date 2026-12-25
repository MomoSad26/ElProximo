# Cambios

## 1.5.1 — Correcciones de la revisión de 1.5.0

### Corregido
- Al eliminar una clienta con historial, sus citas Programadas pasan a Cancelada: ya no ocupan turnos, no aparecen como pendientes ni disparan recordatorios. El diálogo dice cuántas se cancelarán. En las citas de una clienta eliminada ya no se ofrecen Editar, Notificar, Llamar ni Reprogramar.
- El enlace fijo de descarga del README apuntaba a un archivo que no existía. El APK de cada Release pasa a llamarse `ElProximo.apk` (sin tilde ni «!»).
- El botón Atrás de Android, desde cualquier sección distinta de Inicio, vuelve a Inicio; solo desde Inicio sale de la app.
- Los turnos de Ajustes se eligen con el mismo selector de hora, minutos y AM/PM que al agregar una cita (sin reloj) y se muestran en 12 h.
- Importar contactos lee la agenda en segundo plano, sin congelar la app, y rechaza una segunda petición mientras otra está en curso.
- «Compartir turnos» construye los días por calendario: en zonas con cambio de hora, «Próxima semana» ya no empieza en domingo ni pierde un día.

### Mejoras
- Elegir un contacto al crear una clienta ya no pide permiso de contactos (el selector del sistema da acceso solo al contacto elegido). *Importar contactos* sí lo pide.
- Se quita el soporte de escritorio: `sqflite_common_ffi` vuelve a ser solo para tests y no entra en el APK.
- Código repetido unificado: prefijos de país en `lib/utils/phone_codes.dart` y turnos en `lib/utils/shift_schedule.dart`, ambos con tests. Se elimina `coins_home.dart`, que ya no se usaba.

## 1.5.0 — Catálogo seguro, notificaciones SMS y navegación fija

- El catálogo permite mantener servicios activos e inactivos; una pulsación larga (500 ms) mueve un servicio activo a Inactivos o reactiva uno inactivo, con confirmación y Deshacer durante cinco segundos.
- Eliminar servicio realiza un borrado definitivo al terminar la ventana de Deshacer. Si está asociado a cualquier cita (programada, pendiente o historial), se bloquea el borrado y se ofrece moverlo a Inactivos. El estado también puede cambiarse desde Editar servicio.
- La ficha de clienta guarda por separado «Notificar por WhatsApp» y «Notificar por SMS». Con teléfono, ambos empiezan activados; la elección manual se conserva. Sin teléfono, los controles se ocultan y se restauran como activados al agregar uno.
- El SMS abre la aplicación nativa con el mismo texto editable que WhatsApp. El código de país sigue siendo editable y empieza en +53; el número queda vacío con el placeholder «Número de teléfono».
- Inicio muestra el icono de la app junto al nombre del negocio, mantiene solo Agregar cita y Agregar clienta como accesos rápidos y combina el resumen semanal con los ingresos.
- La navegación principal queda en una barra inferior fija de seis secciones. La migración SQLite agrega preferencias SMS y la marca interna para el borrado reversible de servicios, sin cambiar el identificador Android ni el mecanismo de firma.


## 1.4.1 — Selector de hora más grande

- El selector de hora («2:31 PM») usa letra de 30 px y cada parte (hora, minutos, AM/PM) es un botón propio de al menos 64×64 dp, con fondo y borde para distinguirlos.
- Entre las partes hay separación fija; el «:» y el espacio antes de AM/PM no responden a toques.
- La parte tocada se resalta mientras se pulsa.
- En pantallas estrechas (menos de 280 dp disponibles) la letra baja a 24 px y cada parte sigue midiendo al menos 56×56 dp.
- En el formulario de cita la hora va en su propia fila, debajo de la fecha y a todo el ancho; antes compartía fila con la fecha y no cabía a esta escala. Es el mismo campo en crear, editar y reprogramar.
- Se mantiene el formato 12 h y las listas 1–12, 0–59 y AM/PM.

## 1.4.0 — Copias de seguridad, recordatorios y base técnica

### Nuevo
- **Copia de seguridad**: Ajustes → *Guardar copia* exporta todos los datos a un archivo `.db` que se puede guardar en Drive, el correo o un ordenador. *Restaurar copia* lo vuelve a cargar; antes guarda la base actual como `manigest_antes_de_importar.db` y rechaza archivos que no sean de NailStudio o que vengan de una versión más nueva.
- **Recordatorios**: notificación local para la dueña 30 min, 1 h, 2 h o 1 día antes de cada cita programada (desactivado por defecto; Ajustes → Recordatorios). Se reprograman solos al crear, editar, cancelar o restaurar citas y tras reiniciar el teléfono.
- **Aviso de solapamiento**: al guardar una cita a menos de una hora de otra Programada o Pendiente, la app lo avisa y deja elegir entre cambiar la hora o guardar igualmente.

### Corregido
- Al editar una cita, el calendario se abre en la fecha de la cita y no en el día actual.
- El número de citas en la Agenda y el check del color en Ajustes usan texto azul marino: en blanco no se leían sobre los acentos claros. El anillo del color seleccionado ahora es claro (el azul marino no se veía sobre la tarjeta).
- Ajustes mostraba «ManiGest v1.2»; ahora muestra la versión real, que sale de `lib/app_version.dart` y un test comprueba que coincida con `pubspec.yaml`.
- Migración robusta: la base comprueba columna a columna lo que le falta (`codigo_pais`, `telefono_local`, etc.) en lugar de suponer el esquema de la versión anterior. También se aplica al restaurar copias antiguas.
- «Eliminar clienta» con historial ahora se llama **Archivar**, explica qué ocurre, y las archivadas ya no aparecen en la lista (filtro *Mostrar archivadas*) ni en el selector de clienta al crear citas.
- Tras añadir un servicio desde el aviso de catálogo vacío del formulario de cita, el formulario lo muestra al volver.

### Rendimiento y arquitectura
- Las pantallas ya no lanzan consultas a SQLite en cada redibujado: cargan una vez y solo recargan cuando cambian los datos. Escribir en el buscador de clientas filtra en memoria.
- Inicio pide a SQLite solo las citas de hoy, los dos contadores semanales y la suma de ingresos (`SUM` sobre `cerrada_en`, con índice) en lugar de toda la tabla de citas. El Historial se carga de 50 en 50 con *Cargar más*.
- El temporizador de 30 s solo redibuja si alguna cita pasó a Pendiente de cerrar; ya no hay escrituras dentro de `build`.
- `dashboard_shell.dart` pasa de 1685 a ~700 líneas: cada pantalla está en su archivo y los datos usan modelos (`Client`, `Service`, `Appointment`) y `enum AppointmentStatus` en lugar de mapas y textos sueltos.
- `saveAppointment` usa una sola lógica de snapshots para crear y editar. Los teléfonos duplicados se buscan por una columna indexada de dígitos.

### Compilación
- La carpeta `android/` está en el repositorio (mismo `applicationId` `com.example.manigest`, firma configurada en `build.gradle.kts`). El workflow ya no la genera ni la parchea con scripts.
- Flutter fijado a 3.47.8 en CI; `flutter analyze` detiene la compilación ante cualquier aviso; la versión del APK y de la Release se leen de `pubspec.yaml`.

## 1.3.4 — Hora por listas simples y fecha sobre la hora

- Se elimina el reloj visual del selector horario. El campo muestra hora, minutos y AM/PM como tres controles de texto independientes (ejemplo: `2 : 31 PM`).
- Tocar la hora abre una lista del 1 al 12; tocar minutos abre una lista del 0 al 59; tocar AM/PM abre las opciones exclusivas AM y PM. La selección actualiza inmediatamente el campo y cierra la lista.
- Las citas nuevas mantienen la hora actual del dispositivo como valor inicial; crear, editar y reprogramar comparten el mismo campo.
- En Programadas, Pendientes por cerrar e Historial la fecha d/m/aa se mueve encima de la hora, con la misma fuente, tamaño y peso. Se elimina la fecha que aparecía debajo del nombre.
- Se añaden pruebas de interacción para los tres controles y se actualiza la enmienda funcional con la regla definitiva sin reloj ni selector de 24 h.

## 1.3.3 — Selector horario, fecha en Citas e ingresos

- El selector horario tiene tres pasos: reloj exterior 1–12 sin números interiores, rueda independiente de minutos 00–59 y selector explícito AM/PM; precarga la hora actual del dispositivo.
- Programadas, Pendientes por cerrar e Historial muestran fecha d/m/aa sin ceros iniciales junto con la hora de 12 h con AM/PM, conservando el orden de las listas.
- Inicio incorpora Ingresos junto al resumen semanal, con filtros exclusivos Hoy / Semanal / Mensual.
- Ingresos suma solo citas Terminada por su fecha de cierre `cerrada_en`, usa el `precio_total` editable y el símbolo de moneda configurado. Excluye los demás estados y citas sin cierre.
- Se añaden pruebas para el formato de fecha corta y los límites diarios, semanales y mensuales del cálculo.

## 1.3.2 — Nombre NailStudio e icono de aplicación

- Se cambia el nombre visible de la aplicación a **NailStudio**, incluido el título Flutter y la etiqueta del icono Android.
- Se incorpora el nuevo icono cuadrado a sangre, sin bordes blancos, y se generan los iconos adaptativos/legacy de Android durante la compilación.
- Se conserva el nombre interno del paquete Flutter y el identificador Android para no introducir cambios innecesarios en la identidad técnica de la aplicación.
- El APK de esta versión se publica como `NailStudio.apk`; el artefacto de Actions se llama `NailStudio-APK`.

## 1.3.1 — Detalle de cita y acciones reversibles

- El detalle se abre desde Citas, Agenda, Inicio y las últimas 10 citas de la ficha de clienta; las acciones se determinan por el estado actual de la cita.
- Programadas muestra Editar cita, Notificar por WhatsApp, Llamar (si hay teléfono), Reprogramar, Cancelar, Eliminar y Terminar, en ese orden; no muestra No asistió.
- Pendientes por cerrar muestra Llamar (si hay teléfono), Reprogramar, Cancelar, Eliminar, No asistió y Terminar; no aparecen Editar cita ni Notificar por WhatsApp.
- Historial y cualquier cita cerrada solo muestran Eliminar.
- Cancelar, No asistió y Terminar requieren confirmación y permiten Deshacer durante 5 segundos; el temporizador continúa al navegar, retira cada aviso al vencer y restaura el estado previo si se usa Deshacer.
- Reprogramar usa la fecha y hora actuales como valores iniciales y conserva clienta, servicios, total y nota; si la nueva fecha/hora ya pasó, pasa a Pendientes por cerrar.
- Notificar por WhatsApp prepara el texto para la cita seleccionada, permite editarlo antes de abrir WhatsApp y reanuda el flujo después de agregar un teléfono.
- El código de país permite elegir códigos habituales (con +53 por defecto) o escribir otro; al agregar teléfono se activa WhatsApp por defecto, mientras la elección manual del toggle se conserva.
- La fecha del detalle incluye el día de la semana; las horas siguen en formato de 12 horas con AM/PM.

## 1.3.0 — Inicio final, Citas y formato horario

- Inicio queda con saludo, fecha, número de citas de hoy, lista compacta ordenada por hora, cuatro accesos rápidos verticales, contadores semanales y aviso de catálogo vacío condicional.
- Se eliminan de Inicio la próxima cita destacada y el aviso de citas pendientes por cerrar.
- Citas usa solo el selector exclusivo Programadas / Pendientes por cerrar, ambos con contador; Historial se abre en una ventana aparte.
- Historial muestra las citas cerradas más recientes primero y su detalle solo permite eliminar.
- Las citas vencidas pasan a Pendientes por cerrar; las listas de Programadas y Pendientes se ordenan por hora, y el menú rápido usa Terminar / Cancelar / Reprogramar / Eliminar / No asistió.
- Agenda ya no duplica Agregar cita cuando un día está vacío.
- El selector de clienta se integra en un solo campo de búsqueda/selección, con filtrado tolerante y opción Crear nueva clienta en el mismo panel.
- Todas las horas visibles pasan a 12 horas con AM/PM. Los selectores se abren con la hora actual y las fechas con la fecha actual, excepto el día seleccionado desde Agenda.
- Actions se organiza como un único job de compilación por push a main o ejecución manual; el build produce un APK y publica el artefacto y el enlace de Releases.


## 1.2.0 — Pantalla de monedas y ventanas apiladas

- Se elimina la barra lateral fija y se añade una pantalla raíz con seis monedas circulares, icono y nombre.
- Los menús y subflujos se abren en ventanas de pantalla completa con animación y una pila compartida.
- El botón **Volver**, el retroceso del sistema y el gesto de borde recorren la misma pila.
- Las ventanas anteriores permanecen montadas para conservar el desplazamiento, filtros y formularios.
- Tema azul marino predeterminado, textos claros, campos oscuros y bordes de alto contraste.
- La versión Android pasa a 2; GitHub Actions analiza, prueba y genera un APK de lanzamiento firmado. Si no existe una clave válida en Secrets, genera una clave nueva y publica un respaldo privado del material de firma.

## 1.1.0 — Enmienda v1.1 incorporada

- Pila de navegación interna; botón **Volver** y manejo del retroceso del sistema sincronizados.
- Flujo común de confirmación de eliminación con **Cancelar** a la izquierda y **Aceptar** a la derecha.
- Deshacer durante 5 segundos para citas, clientas y desactivación lógica de servicios.
- La ficha de clienta muestra datos editables, acciones y últimas 10 citas con fecha, hora, servicio, precio y estado.
- Código de país **+53** predeterminado para nuevas clientas o fichas sin teléfono; el código se puede editar y se conserva al editar un teléfono guardado.
- SQLite local, transiciones automáticas de citas vencidas, catálogo inactivo/reactivable y mensajes de WhatsApp con vista previa editable.
- CI de GitHub para formato, análisis, pruebas y compilación de APK de depuración.
