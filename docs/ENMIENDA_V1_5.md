# Enmienda 1.3.4 — Selector de hora por texto y fecha en Citas

Esta actualización sustituye el reloj visual descrito en enmiendas anteriores. En caso de contradicción, prevalecen estas reglas.

## Selector de hora
El campo de hora muestra tres partes de texto tocables por separado, por ejemplo `2 : 31 PM`:
- **Hora:** abre una lista simple del 1 al 12. Al elegir, la lista se cierra y se actualiza el texto.
- **Minutos:** abre una lista simple del 0 al 59. Al elegir, la lista se cierra y se actualiza el texto.
- **AM/PM:** abre una lista con AM y PM, mutuamente excluyentes. Al elegir, la lista se cierra y se actualiza el texto.

La hora inicial de una cita nueva es la hora actual del dispositivo. Se usa el mismo campo en creación, edición y reprogramación. El formato visible en toda la app es de 12 horas con AM/PM. No se muestra reloj visual, números interiores, rueda ni selector de 24 horas.

## Fecha en Citas
En Programadas, Pendientes por cerrar e Historial:
- La fecha en formato d/m/aa aparece encima de la hora, dentro de la columna horaria.
- Fecha y hora comparten fuente, tamaño y peso.
- La fecha ya no aparece bajo el nombre de la clienta.
- Se conservan los órdenes de las tres listas y los ejemplos de formato (5/10/26, 17/3/26, 1/3/26).

## Criterios de aceptación
- [ ] El campo muestra hora, minutos y AM/PM como controles de texto separados.
- [ ] Tocar la hora abre una lista 1–12, sin reloj visual.
- [ ] Tocar minutos abre una lista 0–59.
- [ ] Tocar AM/PM abre la selección exclusiva AM/PM.
- [ ] Cada selección actualiza el texto y cierra la lista.
- [ ] Cita nueva precarga la hora del dispositivo y se visualiza en 12 h con AM/PM.
- [ ] La fecha aparece arriba de la hora con el mismo estilo tipográfico en las tres listas.
- [ ] El formato de fecha continúa siendo d/m/aa y los órdenes no cambian.
