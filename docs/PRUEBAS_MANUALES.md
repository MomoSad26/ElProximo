# Lista de pruebas manuales v1.4

## Navegación
- [ ] Desde Inicio abre una ficha interna y pulsa Volver: retorna exactamente a la pantalla anterior.
- [ ] Repite con el botón/gesto Atrás de Android; debe regresar al mismo nivel.

## Clientas
- [ ] Crea una clienta sin teléfono y confirma que el código aparece como +53.
- [ ] Cambia el código, añade un número, guarda y vuelve a editar; el código debe conservarse.
- [ ] Edita nombre, nota, estado y toggle de WhatsApp.
- [ ] Busca un nombre con y sin tilde y con distinta combinación de mayúsculas.
- [ ] Agenda más de diez citas y verifica que la ficha lista solo las diez más recientes.
- [ ] Elimina una clienta sin citas; cancela una vez y confirma otra vez, probando Deshacer dentro de cinco segundos.
- [ ] Archiva una clienta con citas: desaparece de la lista y del selector de citas; aparece con *Mostrar archivadas* y se reactiva desde Editar.

## Catálogo
- [ ] Crea servicios y verifica el orden alfabético.
- [ ] Desactiva un servicio y confirma que pasa a Inactivos y no se ofrece en nuevas citas.
- [ ] Pulsa Deshacer dentro de cinco segundos y confirma su reactivación.
- [ ] Edita precio/nombre y comprueba que las citas anteriores conservan snapshots.

## Citas y agenda
- [ ] Crea una cita con fecha vacía desde Inicio/Citas y verifica validaciones de fecha y hora.
- [ ] Crea otra desde un día de Agenda y verifica que la fecha aparece precargada.
- [ ] Cambia servicios y observa el recálculo del total; modifica el total manualmente y cambia servicios otra vez.
- [ ] Prueba terminar, cancelar, no asistió, reprogramar y eliminar desde el detalle y menú rápido.
- [ ] Crea una cita pasada, reinicia/espera el refresco y verifica Pendiente de cerrar.
- [ ] Elimina una cita y prueba Deshacer dentro de los cinco segundos.
- [ ] Edita una cita de otro mes: el calendario abre en ese mes.
- [ ] Selector de hora: toca hora, minutos y AM/PM con el pulgar; cada uno abre su lista y nunca la vecina. Tocar el «:» no hace nada.
- [ ] Crea una cita a menos de una hora de otra: aparece el aviso; *Cambiar hora* no guarda, *Guardar igualmente* sí.
- [ ] Termina más de 50 citas y comprueba *Cargar más* en Historial.

## WhatsApp y ajustes
- [ ] Prepara una notificación para mañana y otra para una fecha distinta; revisa la frase de fecha.
- [ ] Edita el mensaje y abre WhatsApp sin destinatario fijo al compartir el catálogo.
- [ ] Cambia nombre del negocio, nombre de la dueña, color de acento y moneda; reinicia la app y confirma persistencia.

## Recordatorios
- [ ] En Ajustes elige «30 minutos antes»; Android pide permiso de notificaciones (Android 13+).
- [ ] Crea una cita para dentro de 40 minutos y bloquea el teléfono: llega el aviso alrededor de 10 minutos después.
- [ ] Cancela la cita antes del aviso: el aviso no llega.
- [ ] Reinicia el teléfono con una cita futura programada: el aviso sigue llegando.

## Copia de seguridad
- [ ] *Guardar copia* abre el selector de Android; guarda en Descargas o Drive y aparece «Última copia».
- [ ] Cambia o borra datos, *Restaurar copia* y elige ese archivo: vuelven los datos de la copia.
- [ ] Intenta restaurar una foto u otro archivo: aparece un error y los datos no cambian.
- [ ] Desinstala, reinstala y restaura la copia: vuelven todas las clientas, citas, servicios y ajustes.
