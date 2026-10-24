# Enmienda 1.3.3

# Enmienda consolidada 1.3.3 — Selector de hora, fecha en Citas e ingresos

Esta enmienda complementa y prevalece sobre cualquier regla anterior incompatible en §4.1, §4.3, §5, §9.5, §11.2, §11.4 y §11.7.

## §5 — Formulario de cita / §5.4 Reprogramar: selector de hora
El selector se abre con la hora actual del dispositivo y consta de tres pasos:
1. Reloj de horas único con los números 1–12 en el borde y sin números interiores.
2. Selector independiente de minutos 00–59.
3. Selector visible de dos opciones mutuamente excluyentes: AM y PM.

El resultado se guarda como hora local y se muestra como 12 h con AM/PM en toda la app. Se usa el mismo selector para crear, editar y reprogramar citas, así como para futuros campos de hora.

## §4.3 y §9.5 — Fecha y hora visibles en Citas
Programadas, Pendientes por cerrar e Historial muestran fecha, hora y nombre de la clienta. La fecha se presenta como d/m/aa sin cero inicial: 5/10/26, 17/3/26, 1/3/26 y 9/11/26. Las horas mantienen 12 h y AM/PM. No cambian los órdenes: más próximas primero en Programadas, más antiguas primero en Pendientes por cerrar y más recientes primero en Historial.

## §4.1 y §3.4 — Ingresos en Inicio
El bloque Ingresos se ubica junto al resumen semanal y ofrece filtros mutuamente excluyentes Hoy, Semanal y Mensual. El total usa el símbolo configurado en `simbolo_moneda`.

Solo cuenta una cita cuyo estado sea exactamente `Terminada`; el importe es el valor almacenado en `precio_total`, incluida la edición manual. Los límites del periodo se determinan por `cerrada_en`, no por `fecha_hora`:
- Hoy: desde medianoche local del día actual hasta la medianoche del día siguiente.
- Semanal: lunes 00:00 incluido hasta el lunes siguiente 00:00 excluido.
- Mensual: día 1 del mes actual 00:00 incluido hasta el día 1 del mes siguiente 00:00 excluido.

Se excluyen Cancelada, No_asistio, Pendiente_de_cerrar y Programada, así como las citas Terminada sin `cerrada_en`.

## Criterios de aceptación
- [ ] Reloj de horas con 1–12 en el borde, sin números interiores.
- [ ] Minutos en control separado y AM/PM como selector explícito de una sola opción.
- [ ] La hora inicial coincide con la hora actual del dispositivo y se presenta en 12 h con AM/PM.
- [ ] Cada fila de Citas muestra fecha d/m/aa sin ceros iniciales y mantiene el orden establecido.
- [ ] Ingresos presenta Hoy / Semanal / Mensual, el símbolo configurado y solo suma citas Terminada por `cerrada_en` con el `precio_total` guardado.
