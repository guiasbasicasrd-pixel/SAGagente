# Especificación de seguridad operativa

- **Proyecto:** ElvisLab
- **Versión de referencia:** `config.json` 1.8.1
- **Estado:** activa
- **Ámbito:** ejecución segura, reversibilidad, confirmaciones, cancelación y verificación posterior
- **Relacionadas:** `spec-seguridad.md`, `spec-calidad.md`, `spec.md`

---

## 1. Objetivo

Definir cómo se ejecutan las operaciones que modifican el sistema para que el usuario pueda entenderlas, cancelarlas y revertirlas, y para que un fallo no deje el equipo en un estado ambiguo.

La seguridad operativa no sustituye al modelo de amenazas (`spec-seguridad.md`): aquí se define **cómo se comporta** una operación destructiva, no quién puede ejecutarla.

---

## 2. Principios

1. **Reversible por defecto:** si un cambio se puede deshacer, debe existir un undo probado.
2. **Confirmado antes de destruir:** nada masivo o irreversible se ejecuta con un clic.
3. **Observable:** cada paso queda en el log con antes/después y un identificador de operación.
4. **Cancelable:** la cancelación es cooperativa y se detiene entre pasos, no a mitad de una escritura.
5. **Verificado:** no se declara éxito por código de salida; se comprueba el estado final.
6. **Documentado:** lo que no se puede deshacer se dice antes de ejecutarlo.

---

## 3. Requisitos

### RO-01 — Dry-run y simulación

- **Prioridad:** P0
- Toda operación masiva (`-Install`, `-Tweaks`, `-UpgradeAll`, `-WindowsUpdate`, personalización) debe poder simularse con `-DryRun`.
- `-DryRun` no debe escribir en registro, servicios, archivos del sistema ni lanzar instaladores.
- El resumen de simulación indica qué se haría y qué se omitiría.

### RO-02 — Punto de restauración

- **Prioridad:** P0
- Antes de un lote de instalación + tweaks se crea un punto de restauración si la configuración lo permite (`uninstall.createRestorePoint` o `personalization.createRestorePoint`).
- El tweak `restorepoint` se ejecuta primero.
- Si no se puede crear, se avisa y se continúa solo si el usuario lo autorizó.
- La creación y el resultado quedan en el log.

### RO-03 — Guardarraíles de desinstalación

- **Prioridad:** P0
- Por defecto, solo se desinstalan programas reconocidos por el catálogo (`scopeDefault = catalog`).
- `protectPatterns` se evalúa por nombre y editor; los protegidos aparecen deshabilitados.
- El modo “todo el inventario” exige confirmación con nombre, editor y versión.
- No se lanzan desinstaladores interactivos con `allowInteractiveFallback = false`.
- Se bloquean intérpretes y rutas escribibles por el usuario (ver `spec-seguridad.md` RS-06).

### RO-04 — Clasificación de tweaks por riesgo

- **Prioridad:** P1
- Cada tweak debe declarar un riesgo implícito por categoría:

| Riesgo | Categoría | Regla |
| --- | --- | --- |
| Bajo | `Esenciales` | Puede venir activado por defecto. |
| Medio | `Interfaz` | `enabled: false` salvo que sea reversible y visible. |
| Alto | `Avanzados` | `enabled: false` obligatorio, undo obligatorio si existe, advertencia en la descripción. |

- Un tweak de riesgo alto sin undo debe indicarlo en `description` y no puede formar parte de un preset.
- Los tweaks que reinician Explorer piden confirmación o respetan `restartExplorer`.

### RO-05 — Undo obligatorio o declarado

- **Prioridad:** P0
- `registry`, `service` y `hibernation` deben tener operación inversa.
- `restorepoint` no tiene undo y se documenta como tal.
- Si un valor de registro se elimina y no existía antes, el undo debe borrarlo; si existía, debe restaurar el valor original (`undo.set`).
- El undo se prueba en `tests\Integration`.

### RO-06 — Copia de personalización

- **Prioridad:** P1
- Antes de aplicar un modo se guarda `baseline` (una vez) y `last` (cada cambio), incluyendo valores inexistentes.
- **Restaurar estado anterior** y **Restaurar estado original** deben ser acciones separadas y confirmadas.
- El wallpaper se trata como cambio reversible: se guarda la ruta original.

### RO-07 — Cancelación y limpieza

- **Prioridad:** P1
- La GUI escribe `cancel.flag`; el proceso hijo lo consulta entre pasos.
- Un instalador en curso se detiene con `taskkill /T` y se registra como cancelado.
- No se dejan descargas parciales: el archivo se borra si la verificación o la instalación fallan.
- Al cancelar, el estado final indica qué se completó y qué no.

### RO-08 — Verificación posterior

- **Prioridad:** P0
- Instalación: comprobar `installedPath`/`alternatePaths`.
- Tweak de registro: releer el valor y comparar.
- Servicio: comprobar `Status` y `StartType`.
- Hibernación: comprobar `powercfg /a` o el estado resultante.
- Desinstalación: comprobar que la entrada del registro desapareció.
- Si la verificación falla, el resultado es `WARN` o `ERROR`, nunca `OK`.

### RO-09 — Herramientas del sistema

- **Prioridad:** P1
- DNS, reset de red, SFC/DISM, Windows Update y cambio de plan de energía deben:
  - explicar el efecto y el reinicio requerido;
  - pedir confirmación;
  - registrar la acción;
  - indicar si el cambio afecta a todo el equipo o solo al usuario.

### RO-10 — Logs de operación

- **Prioridad:** P1
- Cada ejecución tiene un identificador (`run_<guid>`).
- Se registra: operación, objetivo, resultado, duración y error.
- No se registran secretos (ver `spec-seguridad.md` RS-08).
- El usuario puede abrir el log desde la GUI.

---

## 4. Flujos

### Instalación

1. Validar selección.
2. Crear punto de restauración si aplica.
3. Aplicar tweaks seleccionados (restorepoint primero).
4. Para cada programa: descargar → verificar → ejecutar → verificar ruta → journal.
5. Crear accesos directos si se pidió.
6. Resumen con éxitos, avisos y errores.

### Tweaks

1. Ordenar: `restorepoint` primero.
2. Aplicar y releer.
3. Registrar antes/después.
4. Refrescar shell/Explorer solo si cambió.
5. Al deshacer, orden inverso y sin `restorepoint`.

### Desinstalación

1. Resolver plan (winget → MSI → EXE).
2. Excluir protegidos y `HKCU` en modo elevado.
3. Confirmar lote.
4. Ejecutar con timeout.
5. Verificar desaparición y actualizar inventario.

### Personalización

1. Guardar `baseline`/`last`.
2. Aplicar valores HKCU.
3. Aplicar fondo si corresponde.
4. Notificar shell; reiniciar Explorer según configuración.
5. Ofrecer restauración.

### Herramientas del sistema

1. Explicar efecto y requisitos.
2. Confirmar.
3. Ejecutar en consola visible si requiere interacción (SFC/DISM).
4. Registrar resultado y reinicio pendiente.

---

## 5. Criterios de aceptación

- **CA-O01:** `-DryRun` no modifica el sistema.
- **CA-O02:** Un lote con `createRestorePoint=always` intenta crear el punto y lo registra.
- **CA-O03:** Un programa protegido no se puede desinstalar desde la GUI.
- **CA-O04:** “Todo el inventario” pide confirmación y muestra editor/versión.
- **CA-O05:** Un tweak de riesgo alto no viene activado por defecto.
- **CA-O06:** Todo tweak reversible se puede deshacer y el estado vuelve al original.
- **CA-O07:** Cancelar una instalación deja un estado claro y sin descargas parciales.
- **CA-O08:** El resultado `OK` solo aparece si la verificación posterior pasó.
- **CA-O09:** Las herramientas del sistema piden confirmación y explican el reinicio.
- **CA-O10:** Cada operación tiene un identificador y una entrada en el log.

---

## 6. Pruebas

| Caso | Método |
| --- | --- |
| Dry-run de instalación | `-Headless -Install <id> -NoTweaks -DryRun` |
| Dry-run de tweaks | `-Headless -ApplyOnly -Tweaks <id> -DryRun` |
| Aplicar/deshacer | Clave `HKCU` temporal, comparar antes/después |
| Servicio inexistente | Tweaks con `serviceName` falso → `WARN` |
| Protegido | Programa que coincide con `protectPatterns` → omitido |
| Cancelación | Cancelar durante descarga y durante instalación |
| Verificación | Simular ruta inexistente → `WARN`, no `OK` |
| Restore point | Equipo sin protección del sistema → `WARN` |

---

## 7. Limitaciones conocidas

- UCPD puede impedir cambios en widgets/chat; se omite con aviso.
- El tema oscuro no cubre MMC, Panel de control ni Editor del Registro.
- La desinstalación depende de que el programa esté en el registro o en winget.
- Los cambios que Windows lee al iniciar sesión requieren cerrar sesión.
- `restorepoint` no se puede deshacer desde la app.

---

## 8. Roadmap

| Orden | Acción |
| --- | --- |
| 1 | Clasificar tweaks por riesgo y ajustar `enabled` |
| 2 | Confirmación explícita para “todo el inventario” |
| 3 | Verificación posterior obligatoria en todos los flujos |
| 4 | Identificador de operación y resumen en logs |
| 5 | Pruebas de cancelación y de estado parcial |
| 6 | Documentar en la GUI qué no se puede deshacer |
