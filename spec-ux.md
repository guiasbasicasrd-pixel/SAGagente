# Especificación de UX y accesibilidad

- **Proyecto:** ElvisLab
- **Versión de referencia:** `config.json` 1.8.1
- **Estado:** activa
- **Ámbito:** usabilidad, teclado, lectores de pantalla, DPI, contraste, errores y estados
- **Relacionadas:** `spec-operacion.md`, `spec-calidad.md`

---

## 1. Objetivo

Que la aplicación sea usable y accesible para el mayor número de personas, incluidas las que usan teclado, lectores de pantalla, alto contraste o escalado de DPI, sin perder claridad en operaciones destructivas.

---

## 2. Alcance

### Dentro

- Navegación por teclado y orden de tabulación.
- Nombres y roles accesibles de controles propios (tarjetas, toggles, botones planos).
- Contraste y modo de alto contraste.
- Escalado DPI y tamaño de ventana.
- Mensajes de error, progreso y confirmaciones.
- Búsqueda, filtros y estados vacíos.
- Preparación para localización.

### Fuera

- Rediseño visual completo.
- Temas personalizados por el usuario.
- Soporte de lector de pantalla específico (Narrator/NVDA) más allá de nombres y roles correctos.
- Internacionalización completa en esta versión.

---

## 3. Principios

1. **Visible:** el foco y el estado siempre se ven.
2. **Predecible:** los mismos controles se comportan igual en todas las pestañas.
3. **Recuperable:** todo error dice qué pasó y qué hacer.
4. **No solo color:** el estado se comunica con texto, icono o forma además del color.
5. **Sin sorpresas:** las acciones destructivas se confirman y el botón por defecto es “No”.

---

## 4. Requisitos

### RU-01 — Navegación por teclado

- **Prioridad:** P0
- Orden de tabulación lógico: barra superior → panel lateral → contenido → acciones.
- `Tab`/`Shift+Tab` recorren todos los controles interactivos.
- `Enter`/`Espacio` activan botones y toggles.
- `Esc` cierra diálogos y cancela la edición, no la operación en curso.
- Ningún control queda inaccesible solo con ratón.

### RU-02 — Foco visible

- **Prioridad:** P0
- Todo control con foco muestra un indicador visible (borde o resaltado) con contraste suficiente.
- El foco no se pierde al cambiar de pestaña ni al reconstruir tarjetas.
- Las tarjetas seleccionadas se distinguen del foco.

### RU-03 — Accesibilidad de controles propios

- **Prioridad:** P0
- `ElvisToggle`, tarjetas y botones planos deben exponer:
  - `AccessibleName` (texto visible o descripción),
  - `AccessibleRole` (CheckBox, Button, ListItem),
  - `AccessibleState` (Checked, Selected, Disabled).
- Las tarjetas deben poder seleccionarse con teclado.
- Los iconos decorativos no deben ser el único texto.

### RU-04 — Contraste

- **Prioridad:** P0
- Texto normal: ratio mínimo 4.5:1.
- Texto grande y bordes/iconos de UI: mínimo 3:1.
- No usar color como único indicador de estado; añadir texto (“Instalado”, “Error”).
- En alto contraste, respetar los colores del sistema.

### RU-05 — DPI y escalado

- **Prioridad:** P0
- La app declara PerMonitorV2 (ya configurado).
- Probar al 100 %, 125 %, 150 % y 200 %.
- Sin texto cortado, sin solapamientos y con scroll donde haga falta.
- Los tamaños mínimos de ventana no deben ocultar acciones principales.

> Verificado al 100 % y en el tamaño mínimo de cada ventana (1016×679 principal,
> 760×500 ventana de desarrolladores): sin recortes tras anclar los botones del
> registro y mover «Solo no instalados» a su propia fila. Los porcentajes
> 125–200 % requieren una pantalla real y quedan como prueba manual.

### RU-06 — Mensajes de error

- **Prioridad:** P0
- Formato: qué falló + causa probable + acción recomendada.
- No mostrar excepciones crudas ni rutas internas sin contexto.
- Incluir un identificador de operación para correlacionar con el log.
- Ofrecer “Copiar detalle” y “Abrir registro”.

### RU-07 — Progreso y cancelación

- **Prioridad:** P1
- Mostrar fase actual (“Descargando”, “Verificando”, “Instalando”).
- Progreso determinado cuando se conoce el total; indeterminado si no.
- El botón de cancelar explica que se detiene al terminar el paso actual.
- Mientras se ejecuta, deshabilitar acciones incompatibles y mantener el estado visible.

### RU-08 — Confirmaciones

- **Prioridad:** P0
- Las acciones destructivas muestran: qué se hará, alcance, reversibilidad y botón por defecto “No”.
- “Todo el inventario”, desinstalar protegidos, reset de red y cambios de energía requieren confirmación explícita.
- No usar dobles negaciones (“¿No deseas no continuar?”).

### RU-09 — Búsqueda, filtros y estados vacíos

- **Prioridad:** P1
- Búsqueda por nombre, categoría y editor; sin distinguir mayúsculas.
- Estado vacío claro: “No hay programas que coincidan” con acción para limpiar el filtro.
- Los filtros activos se ven y se pueden quitar.
- “Solo instalados” y “Seleccionar todo” indican su estado.

### RU-10 — Preparación para localización

- **Prioridad:** P2
- No concatenar fragmentos de frase; usar plantillas con marcadores.
- Fechas, números y tamaños con formato cultural.
- Evitar texto dentro de imágenes.
- Los textos visibles deben poder extraerse a un recurso en el futuro.

> Estado: los mensajes usan plantillas `-f` (sin concatenación de fragmentos) y
> no hay texto incrustado en imágenes. La extracción a un catálogo de recursos es
> una fase posterior; no hay traducción en esta versión.

---

## 5. Criterios de aceptación

- **CA-U01:** Se puede instalar, aplicar un tweak y desinstalar usando solo el teclado.
- **CA-U02:** El foco es visible en todos los controles y no se pierde al cambiar de pestaña.
- **CA-U03:** Narrator/NVDA anuncian nombre, rol y estado de tarjetas y toggles.
- **CA-U04:** La interfaz es usable al 200 % de DPI sin texto cortado.
- **CA-U05:** El texto cumple 4.5:1 y los estados no dependen solo del color.
- **CA-U06:** Un error muestra causa y acción, no una excepción cruda.
- **CA-U07:** Cancelar explica el comportamiento y deja un estado claro.
- **CA-U08:** Las acciones destructivas muestran confirmación con “No” por defecto.
- **CA-U09:** La búsqueda y los filtros tienen estado vacío y se pueden limpiar.
- **CA-U10:** En alto contraste se distinguen foco, selección y estado.

---

## 6. Matriz de pruebas

| Área | Método | Criterio |
| --- | --- | --- |
| Teclado | Solo teclado, sin ratón | Todas las acciones alcanzables |
| Foco | Tab en cada pestaña | Orden lógico y foco visible |
| Lector de pantalla | Narrator y NVDA | Nombre, rol y estado correctos |
| DPI | 100/125/150/200 % | Sin recortes ni solapamientos |
| Contraste | Medición de ratios | ≥ 4.5:1 texto, ≥ 3:1 UI |
| Alto contraste | Tema de Windows | Foco y selección visibles |
| Errores | Fallo de descarga y de instalación | Mensaje accionable |
| Cancelación | Cancelar en descarga e instalación | Estado claro |
| Búsqueda | Sin resultados | Estado vacío y limpiar |
| Ventana pequeña | Redimensionar al mínimo | Acciones principales visibles |

---

## 7. Roadmap

| Orden | Acción |
| --- | --- |
| 1 | Revisar `AccessibleName`/`Role` en `ElvisToggle` y tarjetas |
| 2 | Añadir indicador de foco visible en botones planos |
| 3 | Unificar mensajes de error con identificador de operación |
| 4 | Revisar contraste de la paleta actual |
| 5 | Probar 100–200 % DPI y corregir recortes |
| 6 | Añadir estado vacío y limpieza de filtros |
| 7 | Extraer textos a recursos (fase de localización) |
