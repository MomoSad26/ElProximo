# Enmienda 1.4.1 — Tamaño y área táctil del selector de hora

Amplía la enmienda 1.3.4. El formato (12 h con AM/PM) y las tres listas (1–12, 0–59, AM/PM) no cambian.

## Reglas
- Letra grande: 30 px en escala normal y 24 px en pantallas estrechas.
- Cada parte (hora, minutos, AM/PM) es un área táctil independiente de al menos 56×56 dp (64×64 dp en escala normal). Nunca baja de 48×48 dp.
- Separación fija entre partes: el «:» ocupa un hueco propio y hay un espacio antes de AM/PM. Ninguno de los dos responde a toques.
- La parte pulsada se resalta (fondo más intenso) para confirmar el toque.
- En el formulario de cita la hora ocupa su propia fila, debajo de la fecha. Es el mismo campo en crear, editar y reprogramar; cualquier selector de hora futuro debe reutilizar `TwelveHourTimePickerField`.

## Criterios de aceptación
- [ ] Se ve claramente más grande que en 1.4.0.
- [ ] Cada parte mide ≥ 48×48 dp (objetivo 56×56 dp).
- [ ] Hay separación visible entre partes.
- [ ] Tocar el «:» o el espacio no abre ninguna lista.
- [ ] La parte tocada se resalta.
- [ ] Sigue en 12 h con las tres listas.
- [ ] En un teléfono de 320 dp sigue legible y tocable.
