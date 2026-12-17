# Especificación: añadir un programa o un ajuste (tweak)

- **Proyecto:** ElvisLab
- **Versión de referencia:** `config.json` 1.8.1
- **Estado:** vigente
- **Ámbito:** alta de entradas nuevas en `config.json` (sin cambios de código para los tipos ya soportados)

---

## 1. Objetivo

Definir el contrato, las validaciones y los pasos necesarios para añadir:

1. un **programa** a la pestaña *Instalar* (descarga directa verificada y/o winget), con detección de instalación, inventario, desinstalación y acceso directo opcional;
2. un **ajuste** a la pestaña *Ajustes* (registro, punto de restauración, servicio o hibernación), con su operación de deshacer cuando sea posible.

El resultado debe ser una entrada que la GUI y el modo `-Headless` consuman sin tocar los módulos de PowerShell.

---

## 2. Alcance

### 2.1 Dentro del alcance

- Añadir, modificar o eliminar entradas de los arrays `files`, `shortcuts` y `tweaks` de `config.json`.
- Elegir motor (Directo o Winget), reglas de verificación, detección de ruta instalada y reglas de inventario.
- Definir tweaks de los tipos existentes: `registry`, `restorepoint`, `service`, `hibernation`.

### 2.2 Fuera del alcance

- Crear tipos de tweak nuevos (requiere código; ver §11).
- Instalar paquetes portables/ZIP, scripts o instaladores interactivos (el motor Directo solo ejecuta `.exe`/`.msi` con argumentos silenciosos).
- Publicar el `.exe`, cambiar la versión de la aplicación o tocar la firma del build.
- Traducir textos o rediseñar la interfaz.

---

## 3. Contexto técnico

Flujo de una entrada:

```
config.json
   └─ Read-ConfigFile (modules\10-Config.ps1)  → valida y normaliza
        ├─ GUI (modules\80-Gui.ps1 + 70-UiTypes.ps1) → tarjetas, categorías, checkboxes
        └─ Headless (modules\60-Headless.ps1)
             ├─ programas: 20-Install.ps1 (descarga, integridad, instalador, winget)
             ├─ tweaks:    30-Tweaks.ps1 (aplicar / deshacer)
             ├─ accesos:   50-Shortcuts.ps1
             └─ inventario/desinstalación: 25-Inventory.ps1
```

Consecuencias:

- Los **ids** son la clave estable: se usan en `-Install`, `-Tweaks`, `shortcuts[].fileId`, el journal de instalación y el inventario.
- Las **categorías son texto libre**: la GUI agrupa por el valor de `category` y crea los grupos que encuentre.
- Los **defaults** se aplican al leer la configuración, no en la GUI. Un campo omitido toma el valor indicado en esta especificación.
- Un error de validación en **cualquier** entrada impide arrancar la aplicación (`Read-ConfigFile` lanza y el proceso termina con código 1).

---

## 4. Requisitos generales

| ID | Requisito |
| --- | --- |
| RG-01 | `config.json` debe seguir siendo JSON válido (sin comentarios ni comas finales). |
| RG-02 | Los `id` deben ser únicos, estables, en minúsculas y sin espacios (se comparan sin distinguir mayúsculas). |
| RG-03 | No se renombra un `id` ya publicado: rompe journal, inventario y accesos directos existentes. |
| RG-04 | Los textos visibles (`name`, `description`) deben estar en español y sin depender de acentos en identificadores. |
| RG-05 | Añadir entradas de tipos ya soportados **no** requiere editar `modules\*.ps1` ni `modules\manifest.json`. |
| RG-06 | Toda ruta de archivo admite variables de entorno (`%ProgramFiles%`, `%LocalAppData%`, …). Las rutas de registro admiten `HKCU:` y `HKLM:`. |
| RG-07 | En JSON, la barra invertida se escribe doble: `"HKLM:\\SOFTWARE\\..."`. |

---

## 5. Añadir un programa (`files[]`)

### 5.1 Ubicación y forma

Cada programa es un objeto dentro del array `files`:

```json
"files": [
  {
    "id": "mi-programa",
    "name": "Mi Programa",
    "wingetId": "Editor.MiPrograma",
    "category": "Utilidades",
    "...": "..."
  }
]
```

### 5.2 Contrato de campos

| Campo | Obligatorio | Tipo | Default | Regla |
| --- | --- | --- | --- | --- |
| `id` | No | string | nombre del `destination` sin extensión | Único (case-insensitive). Recomendado declararlo siempre. |
| `name` | No | string | `id` | Nombre mostrado, del journal y base de la regla de inventario por defecto. |
| `wingetId` | No* | string | `''` | Id exacto del paquete. *Obligatorio para el motor Winget, `-Upgrade` y `-Uninstall` con winget. |
| `category` | No | string | `Programas` | Texto libre; crea un grupo en la vista de tarjetas. |
| `badgeText` | No | string | `''` | Texto corto del badge (2–3 caracteres). |
| `badgeColor` | No | string | `''` | Formato `#RRGGBB`. Si falta, se usa una paleta interna o el azul por defecto. |
| `icon` | No | string | `''` | Ruta local (relativa al script o absoluta) a `.ico`/imagen. Si falta, se extrae el icono de `installedPath`. |
| `source` | **Sí** | string | — | URL **HTTPS** del instalador. Se rechaza `http://`. |
| `destination` | **Sí** | string | — | Solo nombre de archivo, sin carpetas. La extensión decide cómo se ejecuta. |
| `sha256` | No | string | `''` | 64 caracteres hexadecimales (se normaliza a mayúsculas). |
| `publisher` | No | string | `''` | CN u O exactos del certificado Authenticode. |
| `allowUnverified` | No | bool | `false` | Permite instalar sin hash ni firma. Solo con justificación. |
| `wingetOnly` | No | bool | `false` | El motor Directo la omite (aviso, no error). |
| `installArgs` | No | string | `''` | Argumentos silenciosos. En `.msi` se añaden tras `/i "<archivo>"`. |
| `installTimeoutSec` | No | int | `900` | Mínimo 30. Al superarse se mata el instalador y sus hijos. |
| `downloadTimeoutSec` | No | int | `600` | Mínimo 30. |
| `successExitCodes` | No | int[] | `[0, 3010, 1641]` | Códigos aceptados; cualquier otro se considera fallo. |
| `installedPath` | No | string | `''` | Ruta esperada tras instalar. **Debe ser un archivo existente** para contar como instalado. |
| `alternatePaths` | No | string[] | `[]` | Rutas alternativas (por ejemplo, instalación por usuario). |
| `uninstall` | No | object | `null` | Regla de inventario (ver §5.6). |

### 5.3 Validaciones que se aplican al cargar

| ID | Validación | Error |
| --- | --- | --- |
| RP-01 | `source` y `destination` no vacíos | `La entrada de 'files' #N no tiene 'source' o 'destination'.` |
| RP-02 | `source` empieza por `https://` | `El origen de '...' debe usar HTTPS.` |
| RP-03 | `destination` es solo un nombre de archivo | `El 'destination' de '...' debe ser solo un nombre de archivo.` |
| RP-04 | `id` único | `Id de programa duplicado: ...` |
| RP-05 | `sha256` vacío o 64 hex | `El sha256 de '...' no tiene 64 caracteres hexadecimales.` |
| RP-06 | `installTimeoutSec`/`downloadTimeoutSec` ≥ 30 | Se elevan a 30 |
| RP-07 | `matchNames` y `matchPublisher` son regex válidas | `El patron '...' ... no es una expresion regular valida.` |
| RP-08 | `shortcuts[].fileId` existe en `files` | `El acceso directo '...' apunta a un programa que no existe en 'files'.` |

### 5.4 Motor de instalación y verificación

**Selección de motor**

| Situación | Comportamiento |
| --- | --- |
| `-Backend winget` / botón *Winget* | `winget install --id <wingetId> --exact --silent --source winget`. Si `installedPath` ya existe, usa `upgrade`. |
| `winget` no disponible | Error controlado; instala App Installer desde Microsoft Store. |
| `-Backend direct` / botón *Directo* y `wingetOnly: false` | Descarga `source`, verifica y ejecuta el instalador. |
| `-Backend direct` y `wingetOnly: true` | Se omite con aviso: `Requiere motor Winget`. |

**Reglas de integridad (motor Directo)**

| Caso | Resultado |
| --- | --- |
| Hay `sha256` | Se compara el hash del archivo descargado. |
| Hay `publisher` | Se exige firma Authenticode `Valid` y que el CN/O coincida exactamente (sin distinguir mayúsculas). |
| Hash no coincide pero hay `publisher` | Se acepta si la firma es válida del editor; se registra advertencia con el hash obtenido. |
| No hay hash ni `publisher` | **Falla** salvo `allowUnverified: true`. |
| Archivo ya descargado | Se reutiliza si el `sha256` coincide o, sin hash, si la firma sigue siendo válida. |

Requisito: incluir **al menos uno** de `sha256` o `publisher`. `allowUnverified` solo se admite en casos justificados (paquetes MSIX, enlaces de la Store o editores que no firman).

**Ejecución**

- `.msi` → `msiexec.exe /i "<archivo>" <installArgs>`.
- Otro → se ejecuta el archivo con `installArgs`.
- El archivo queda abierto en solo lectura desde la verificación hasta el arranque del instalador (protección TOCTOU).
- Descargas en `%TEMP%\ElvisLab\downloads\<destination>`.

### 5.5 Detección de instalación

`Resolve-InstalledPath` recorre `installedPath` y luego `alternatePaths`, expande variables y devuelve la primera ruta que **exista y sea un archivo**.

- Si hay ruta: la tarjeta muestra `Instalado` y se usa como destino del acceso directo.
- Si el instalador termina bien pero no se encuentra la ruta: estado `Instalado, ruta no encontrada` (advertencia, no error).
- Sin `installedPath` ni `alternatePaths` no hay detección visual ni destino automático para accesos directos.

### 5.6 Inventario y desinstalación

El inventario lee las entradas de *Desinstalar programas* del registro y las asocia al catálogo mediante una regla.

**Regla explícita** (`files[].uninstall`):

```json
"uninstall": {
  "matchNames": [ "^Mi Programa( |$)" ],
  "matchPublisher": "Mi Editor"
}
```

- `matchNames`: regex sobre `DisplayName`. Sirve para reconocer **todas las versiones**.
- `matchPublisher`: regex opcional sobre `Publisher`.
- La regla solo se usa si hay al menos un patrón o editor.

**Regla por defecto** (sin bloque `uninstall`): el `name` del catálogo al inicio del `DisplayName`, con límite de palabra. Ejemplo: `Git` no casa con `GitHub CLI`.

**Desinstalación con winget**: solo se usa cuando la versión instalada coincide con el sufijo del `wingetId` (`Python.Python.3.14` → `3.14.x`). En el resto de casos se usa el `UninstallString`/`QuietUninstallString` del registro.

Además, `uninstall.protectPatterns` (bloque global) impide desinstalar nombres o editores protegidos.

### 5.7 Acceso directo (opcional)

Se declara en `shortcuts[]`:

```json
{
  "name": "Mi Programa",
  "fileName": "Mi Programa.lnk",
  "location": "Desktop",
  "fileId": "mi-programa",
  "description": "Mi Programa"
}
```

| Campo | Regla |
| --- | --- |
| `fileId` o `target` | Uno de los dos es obligatorio. |
| `location` | `Desktop`, `StartMenu` o una carpeta (admite variables). |
| `fileName` | Solo nombre; se añade `.lnk` si falta. |
| `arguments`, `description`, `icon` | Opcionales. |

Si el destino no existe, el acceso se omite con advertencia (no rompe la instalación).

### 5.8 Procedimiento

1. **Obtener la URL HTTPS** del instalador oficial (no mirrors de terceros).
2. **Comprobar que responde**:

   ```powershell
   Invoke-WebRequest -Uri '<URL>' -Method Head -UseBasicParsing | Select-Object StatusCode
   ```

3. **Calcular el SHA256** (recomendado):

   ```powershell
   $dest = Join-Path $env:TEMP ([IO.Path]::GetFileName('<URL>'))
   Invoke-WebRequest -Uri '<URL>' -OutFile $dest -UseBasicParsing
   (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash
   ```

4. **Obtener el editor del certificado** (si se usa `publisher`):

   ```powershell
   Get-AuthenticodeSignature -LiteralPath $dest |
       Select-Object Status, @{n='Subject';e={$_.SignerCertificate.Subject}}
   ```

   Usar el valor de `CN=` u `O=` exactamente como aparece.

5. **Localizar el `wingetId`** (obligatorio para actualizar/desinstalar con winget):

   ```powershell
   winget search "<nombre>"
   ```

6. **Localizar la ruta instalada** (archivo ejecutable real) y, si procede, la variante por usuario.
7. **Añadir el objeto** a `files` con `id` en minúsculas.
8. **Añadir el acceso directo** a `shortcuts` si se quiere.
9. **Validar** (ver §9): cargar el JSON, `-SelfTest` y `-DryRun`.
10. **Probar** la instalación real y comprobar que la tarjeta pasa a `Instalado`.

### 5.9 Ejemplo completo

Los valores entre `<>` son marcadores: sustituirlos por datos reales.

```json
{
  "id": "mi-programa",
  "name": "Mi Programa",
  "wingetId": "<Editor.MiPrograma>",
  "category": "Utilidades",
  "badgeText": "MP",
  "badgeColor": "#2F6FED",
  "icon": "",
  "source": "https://ejemplo.com/descargas/MiPrograma-1.0-x64.exe",
  "destination": "MiPrograma-1.0-x64.exe",
  "sha256": "<64 CARACTERES HEXADECIMALES>",
  "publisher": "<Nombre exacto del certificado>",
  "installArgs": "/S",
  "installTimeoutSec": 300,
  "successExitCodes": [ 0, 3010 ],
  "installedPath": "%ProgramFiles%\\MiPrograma\\MiPrograma.exe",
  "alternatePaths": [
    "%LocalAppData%\\Programs\\MiPrograma\\MiPrograma.exe"
  ],
  "uninstall": {
    "matchNames": [ "^Mi Programa( |$)" ],
    "matchPublisher": "<Editor>"
  }
}
```

---

## 6. Añadir un ajuste (`tweaks[]`)

### 6.1 Ubicación y forma

```json
"tweaks": [
  {
    "id": "mi-ajuste",
    "name": "Mi ajuste - Activar",
    "type": "registry",
    "category": "Interfaz",
    "enabled": false,
    "description": "Qué hace y si requiere cerrar sesión o reiniciar.",
    "...": "..."
  }
]
```

### 6.2 Campos comunes

| Campo | Obligatorio | Tipo | Default | Regla |
| --- | --- | --- | --- | --- |
| `id` | No | string | `tweakN` | Único (case-insensitive). Declararlo siempre. |
| `name` | No | string | `id` | Texto del checkbox. |
| `type` | No | string | `registry` | `registry`, `restorepoint`, `service` o `hibernation`. |
| `category` | No | string | `Ajustes` | Agrupación en la pestaña *Ajustes*. |
| `enabled` | No | bool | `true` | Estado inicial del checkbox y tweaks aplicados por defecto en headless. |
| `description` | No | string | `''` | Texto de ayuda bajo el checkbox. |
| `refresh` | No | string | `none` | `none`, `shell` o `explorer` (ver §6.8). |

Errores de validación:

- `El tweak '<id>' tiene un tipo desconocido: <tipo>`
- `El tweak '<id>' tiene un 'refresh' no valido: <valor>`
- `Id de tweak duplicado: <id>`

**Semántica de `enabled`**

- GUI: marca/desmarca el checkbox al abrir.
- Headless sin `-Tweaks`: solo se aplican los tweaks con `enabled: true`.
- Headless con `-Tweaks id1,id2`: se aplican exactamente esos, aunque `enabled` sea `false`.

### 6.3 Tipo `registry`

Dos formas equivalentes.

**Un solo valor**

```json
{
  "id": "mi-ajuste",
  "name": "Mi ajuste - Activar",
  "type": "registry",
  "category": "Interfaz",
  "enabled": false,
  "path": "HKCU:\\Software\\Ejemplo",
  "valueName": "Activar",
  "value": 1,
  "kind": "DWord",
  "undo": { "action": "remove" },
  "description": "Activa la función de ejemplo."
}
```

**Varios valores**

```json
{
  "id": "mi-ajuste",
  "name": "Mi ajuste - Activar",
  "type": "registry",
  "category": "Interfaz",
  "enabled": false,
  "values": [
    { "path": "HKCU:\\Software\\Ejemplo", "valueName": "A", "value": 1, "kind": "DWord", "undo": { "action": "set", "value": 0, "kind": "DWord" } },
    { "path": "HKCU:\\Software\\Ejemplo", "valueName": "B", "value": "texto", "kind": "String", "undo": { "action": "remove" } },
    { "path": "HKLM:\\SOFTWARE\\Policies\\Ejemplo", "valueName": "C", "value": 1, "kind": "DWord", "optional": true, "undo": { "action": "remove" } }
  ],
  "description": "Aplica varios valores."
}
```

Reglas:

- `path`: obligatorio (o `entry.path` como valor por defecto en cada elemento de `values`).
- `valueName`: obligatorio.
- `kind`: `DWord` (default), `QWord`, `String`, `ExpandString`, `MultiString`, `Binary` o `None`.
- Si hay `values`, se ignoran los campos sueltos `path`, `valueName`, `value` y `kind` del objeto.
- `optional: true`: si Windows bloquea el valor (políticas, UCPD), se registra advertencia y el resto del tweak continúa.
- Solo se admiten hives `HKLM` y `HKCU`. `HKCR`, `HKU` o rutas sin hive lanzan `Ruta de registro no soportada`.
- Escritura con reintentos (3 intentos) para claves de directiva bloqueadas temporalmente.
- `Binary`: se convierte a `byte[]` antes de escribir. Formatos aceptados: `"90 12 03 80"`, `"90,12,03,80"` o `"90120380"` (también con prefijo `0x` por byte). Si el texto no es hexadecimal o tiene un número impar de dígitos, el tweak falla al aplicarse con un mensaje explícito.

**Undo** (`undo`):

| Forma | Efecto |
| --- | --- |
| `{ "action": "remove" }` (default) | Elimina el valor. |
| `{ "action": "set", "value": 1, "kind": "DWord" }` | Restaura un valor concreto. |

Si no se declara `undo`, se asume `remove`. Para valores que Windows crea por defecto, declarar `set` con el valor original.

### 6.4 Tipo `restorepoint`

```json
{
  "id": "restorepoint",
  "name": "Crear punto de restauración antes de cambios",
  "type": "restorepoint",
  "category": "Esenciales",
  "enabled": true,
  "description": "Crea un punto de restauración del sistema antes de instalar."
}
```

- No usa `path`, `values`, `serviceName` ni `action`.
- Habilita la protección del sistema en `%SystemDrive%`, pone temporalmente `SystemRestorePointCreationFrequency=0`, ejecuta `Checkpoint-Computer` y restaura el valor previo.
- Un fallo (por ejemplo, protección deshabilitada por directiva) se registra como `WARN`, **no** aborta el proceso.
- No tiene undo: al deshacer se avisa y se omite.
- Se ejecuta **antes** que el resto de tweaks, tanto en instalación como en `-ApplyOnly`.

### 6.5 Tipo `service`

```json
{
  "id": "diagtrack",
  "name": "Servicio DiagTrack - Desactivar",
  "type": "service",
  "category": "Avanzados",
  "enabled": false,
  "serviceName": "DiagTrack",
  "startupType": "Disabled",
  "stopService": true,
  "undoStartupType": "Automatic",
  "undoStartService": true,
  "description": "Detiene y desactiva el servicio de telemetría DiagTrack."
}
```

| Campo | Default | Valores |
| --- | --- | --- |
| `serviceName` | — (obligatorio) | Nombre corto del servicio. |
| `startupType` | `Disabled` | `Automatic`, `Manual`, `Disabled`. |
| `stopService` | `true` | Detiene el servicio si está en ejecución. |
| `undoStartupType` | `Automatic` | `Automatic`, `Manual`, `Disabled`. |
| `undoStartService` | `true` | Arranca el servicio al deshacer. |

Si el servicio no existe, se registra `WARN` y el tweak se considera completado (no falla el lote).

### 6.6 Tipo `hibernation`

```json
{
  "id": "hibernation",
  "name": "Hibernación - Desactivar",
  "type": "hibernation",
  "category": "Avanzados",
  "enabled": false,
  "action": "disable",
  "description": "Ejecuta powercfg /hibernate off."
}
```

- `action`: `disable` (default) o `enable`.
- Aplica `powercfg.exe /hibernate off|on`; el undo aplica lo contrario.
- Si `powercfg` devuelve un código distinto de 0, el tweak falla con el mensaje de error.

### 6.7 Orden de ejecución y deshacer

| Momento | Orden |
| --- | --- |
| Aplicar (instalación o `-ApplyOnly`) | `restorepoint` primero; después el resto en el orden de `config.json`. |
| Deshacer (`-UndoTweaks`) | Orden inverso, excluyendo `restorepoint`. |

Un fallo en un tweak se registra como `ERROR` y continúa con el siguiente; al final el proceso termina con código 2 si hubo fallos.

### 6.8 `refresh`

| Valor | Efecto |
| --- | --- |
| `none` (default) | No notifica nada. |
| `shell` | Envía `WM_SETTINGCHANGE` (`ImmersiveColorSet`), `WM_THEMECHANGED`, `WM_SYSCOLORCHANGE` y `SHChangeNotify`. |
| `explorer` | Hace lo anterior y reinicia `explorer.exe` **solo si algún valor cambió realmente**. |

Usar `refresh` solo cuando el cambio no se refleje sin notificar al shell (tema, colores, asociaciones visuales). No usar `explorer` en tweaks que no sean visuales.

### 6.9 Categorías y presets

- Cualquier `category` crea un grupo en la pestaña *Ajustes*.
- Convención actual: `Esenciales`, `Interfaz`, `Avanzados`.
- Los botones de preset dependen del texto exacto:
  - *Recomendados* → `category == "Esenciales"`
  - *Avanzados* → `category == "Avanzados"`
  - *Mínimo* → ids `restorepoint` y `telemetry`
  - *Todo* / *Ninguno* → todos / ninguno

Si se usa una categoría nueva, el tweak aparecerá correctamente pero no entrará en los presets por categoría.

### 6.10 Procedimiento

1. **Elegir el tipo** y comprobar que el efecto no está ya cubierto por otro tweak.
2. **Documentar** en `description` qué cambia y si requiere cerrar sesión o reiniciar.
3. **Definir la operación inversa**:
   - registro: `undo.set` si el valor tenía un valor previo conocido; `undo.remove` si no existía.
   - servicio/hibernación: `undoStartupType`/`undoStartService` o la acción contraria.
   - restorepoint: no aplica.
4. **Marcar `optional: true`** en valores que Windows pueda proteger (políticas, UWP, UCPD).
5. **Elegir `category` y `enabled`** según el riesgo. Los tweaks agresivos deben ir con `enabled: false`.
6. **Añadir el objeto** a `tweaks` con un `id` en minúsculas.
7. **Validar y probar** (ver §9): aplicar, reaplicar (idempotencia) y deshacer.

### 6.11 Ejemplos

**Registro con varios valores y undo mixto**

```json
{
  "id": "ejemplo-multivalor",
  "name": "Ejemplo multivalor - Activar",
  "type": "registry",
  "category": "Interfaz",
  "enabled": false,
  "values": [
    { "path": "HKCU:\\Software\\Ejemplo", "valueName": "Activo", "value": 1, "kind": "DWord", "undo": { "action": "set", "value": 0, "kind": "DWord" } },
    { "path": "HKCU:\\Software\\Ejemplo", "valueName": "Modo", "value": "compacto", "kind": "String", "undo": { "action": "remove" } }
  ],
  "refresh": "shell",
  "description": "Activa el modo compacto y notifica al shell."
}
```

**Servicio**

```json
{
  "id": "ejemplo-servicio",
  "name": "Servicio de ejemplo - Desactivar",
  "type": "service",
  "category": "Avanzados",
  "enabled": false,
  "serviceName": "NombreDelServicio",
  "startupType": "Manual",
  "stopService": false,
  "undoStartupType": "Automatic",
  "undoStartService": true,
  "description": "Ejemplo de servicio."
}
```

---

## 7. Matriz de errores de carga

| Origen | Mensaje (extracto) |
| --- | --- |
| JSON inválido | `config.json no es un JSON valido: ...` |
| Programa sin source/destination | `La entrada de 'files' #N no tiene 'source' o 'destination'.` |
| URL no HTTPS | `El origen de '...' debe usar HTTPS.` |
| Destino con ruta | `El 'destination' de '...' debe ser solo un nombre de archivo.` |
| Id de programa repetido | `Id de programa duplicado: ...` |
| SHA256 mal formado | `El sha256 de '...' no tiene 64 caracteres hexadecimales.` |
| Regex inválida | `El patron '...' ... no es una expresion regular valida.` |
| Id de tweak repetido | `Id de tweak duplicado: ...` |
| Tipo de tweak desconocido | `El tweak '...' tiene un tipo desconocido: ...` |
| `refresh` inválido | `El tweak '...' tiene un 'refresh' no valido: ...` |
| Registro sin path/valueName | `El tweak '...' no tiene 'path'.` / `... no tiene 'valueName'.` |
| Kind inválido | `El tweak '...' tiene un tipo de valor de registro desconocido: ...` |
| Undo inválido | `Accion de deshacer desconocida: ...` |
| Servicio sin nombre | `El tweak '...' no tiene 'serviceName'.` |
| StartupType inválido | `El tweak '...' tiene un 'startupType' no valido: ...` |
| Acción de hibernación inválida | `El tweak '...' tiene una accion de hibernacion no valida: ...` |
| Acceso a programa inexistente | `El acceso directo '...' apunta a un programa que no existe en 'files'.` |

---

## 8. Criterios de aceptación

### 8.1 Generales

- **CA-G1:** `Get-Content config.json -Raw | ConvertFrom-Json` no produce error.
- **CA-G2:** `.\ElvisLab.ps1 -SelfTest` termina con código 0 (sin URLs caídas ni entradas sin verificación).
- **CA-G3:** La GUI arranca y muestra la entrada en su categoría sin excepciones.
- **CA-G4:** `-Headless -DryRun` no escribe en el sistema y termina correctamente.

### 8.2 Programa

- **CA-P1:** La tarjeta aparece agrupada bajo `category`, con `name`, badge e icono.
- **CA-P2:** La búsqueda encuentra el programa por nombre o categoría.
- **CA-P3:** `-Headless -Install <id> -NoTweaks -DryRun` descarga y verifica (hash/firma) y termina con código 0.
- **CA-P4:** La instalación real con motor Directo deja la tarjeta en `Instalado` (la ruta existe).
- **CA-P5:** Con `wingetId`, el motor Winget instala o actualiza y termina con código 0.
- **CA-P6:** Con `wingetOnly: true`, el motor Directo lo omite con aviso y sin marcar error.
- **CA-P7:** Un hash incorrecto o una firma de otro editor **aborta antes** de ejecutar el instalador.
- **CA-P8:** El acceso directo se crea en la ubicación indicada y apunta al ejecutable instalado.
- **CA-P9:** El inventario reconoce la instalación, muestra la versión y permite desinstalarla.
- **CA-P10:** Un programa protegido por `uninstall.protectPatterns` no se desinstala.

### 8.3 Tweak

- **CA-T1:** Aparece en la pestaña *Ajustes* bajo su categoría, con el checkbox en el estado de `enabled`.
- **CA-T2:** Aplicarlo dos veces es idempotente: la segunda vez registra `Tweak ya estaba aplicado` y no reinicia Explorer si nada cambió.
- **CA-T3:** `-UndoTweaks` restaura el valor anterior (`set`) o elimina el valor (`remove`).
- **CA-T4:** Un valor `optional` bloqueado genera `WARN` y no impide aplicar el resto.
- **CA-T5:** Un `service` inexistente genera `WARN` y no falla el lote.
- **CA-T6:** `restorepoint` se ejecuta primero; al deshacer se omite con aviso.
- **CA-T7:** `refresh: explorer` solo reinicia Explorer cuando hubo cambios reales.
- **CA-T8:** `-ApplyOnly -Tweaks <id>` y `-UndoTweaks -Tweaks <id>` terminan con código 0 en un sistema limpio.

---

## 9. Plan de pruebas

Ejecutar en PowerShell **como Administrador**:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force

# 1. JSON y contrato
Get-Content .\config.json -Raw | ConvertFrom-Json | Out-Null
.\ElvisLab.ps1 -SelfTest

# 2. Programa: descarga + integridad, sin ejecutar
.\ElvisLab.ps1 -Headless -Install <id> -NoTweaks -DryRun

# 3. Programa: instalación real (Directo)
.\ElvisLab.ps1 -Headless -Install <id> -NoTweaks

# 4. Programa: instalación/actualización con winget
.\ElvisLab.ps1 -Headless -Backend winget -Install <id> -NoTweaks

# 5. Tweak: aplicar y deshacer
.\ElvisLab.ps1 -Headless -ApplyOnly -Tweaks <id>
.\ElvisLab.ps1 -Headless -ApplyOnly -Tweaks <id>   # idempotencia
.\ElvisLab.ps1 -Headless -UndoTweaks -Tweaks <id>

# 6. Accesos directos
.\ElvisLab.ps1 -Headless -Install <id> -NoTweaks -Shortcuts

# 7. Inventario y desinstalación
.\ElvisLab.ps1 -Headless -ListInstalled
.\ElvisLab.ps1 -Headless -UninstallInstalled -Match <id> -DryRun
```

Comprobaciones manuales en la GUI:

1. La tarjeta aparece en su categoría y con el badge correcto.
2. El estado inicial es `No instalado` / `Instalado` según corresponda.
3. El tweak aparece con su descripción y categoría.
4. *Aplicar ajustes* y *Deshacer seleccionados* funcionan.
5. El log (`%LOCALAPPDATA%\ElvisLab\logs`) no contiene `ERROR` inesperados.

---

## 10. Checklist de alta

**Programa**

- [ ] `id` único, en minúsculas, estable.
- [ ] `source` es HTTPS y responde.
- [ ] `destination` es solo un nombre de archivo y su extensión es la correcta (`.exe`/`.msi`).
- [ ] `sha256` y/o `publisher` presentes (o `allowUnverified` justificado).
- [ ] `installArgs` probados en modo silencioso.
- [ ] `successExitCodes` incluye los códigos reales del instalador.
- [ ] `installedPath` apunta a un archivo que existe tras instalar.
- [ ] `wingetId` correcto (si se quiere actualizar/desinstalar con winget).
- [ ] `uninstall` reconoce todas las versiones (especialmente si hay varias).
- [ ] Acceso directo creado y probado (si aplica).
- [ ] `-SelfTest` y `-DryRun` en verde.

**Tweak**

- [ ] `id` único, en minúsculas, estable.
- [ ] `type` y campos obligatorios del tipo correctos.
- [ ] `kind` válido y valor con el formato adecuado.
- [ ] `undo` declarado (o `remove` consciente).
- [ ] `optional: true` en valores potencialmente protegidos.
- [ ] `refresh` solo si es necesario.
- [ ] `category` coherente con los presets.
- [ ] `enabled: false` si el cambio es agresivo o poco común.
- [ ] `description` indica efecto y necesidad de cerrar sesión/reiniciar.
- [ ] Aplicar, reaplicar y deshacer probados.
- [ ] `-SelfTest` en verde.

---

## 11. Cuándo hay que tocar código

| Cambio | Archivos |
| --- | --- |
| Nuevo programa o acceso directo de tipos existentes | Solo `config.json` |
| Nuevo tweak de tipo existente | Solo `config.json` |
| Nuevo **tipo** de tweak | `modules\10-Config.ps1` (validación y objeto), `modules\30-Tweaks.ps1` (`Invoke-Tweak`, `Invoke-UndoTweak`); revisar orden en `modules\60-Headless.ps1` |
| Nuevo motor de instalación (ZIP, script, portable) | `modules\20-Install.ps1`, `modules\60-Headless.ps1`, GUI (`70-UiTypes.ps1`/`80-Gui.ps1`) |
| Cambiar presets de tweaks o categorías fijas | `modules\80-Gui.ps1` |
| Nuevos campos de configuración global | `modules\10-Config.ps1` y `docs`/README |

> Regla: si el cambio se puede expresar con los campos de esta especificación, **no** se modifica código. Así se mantiene la compatibilidad con `ElvisLab.exe` ya compilado y con el bootstrap remoto.

Toda entrada nueva debe cumplir además `spec-seguridad.md`: HTTPS, hash/firma, sin rutas UNC y sin valores que se evalúen como código.

---

## 12. Documentos relacionados

- `spec-seguridad.md`: modelo de confianza y controles de seguridad.
- `spec-calidad.md`: esquema, pruebas, CI y release.
- `spec-cumplimiento.md`: licencia, privacidad, marcas y comunidad.
- `spec-operacion.md`: seguridad operativa y reversibilidad.
- `spec-ux.md`: accesibilidad y experiencia de uso.

---

## 13. Catálogo de desarrolladores (`devCatalog`)

Listado aparte con los programas más usados por desarrolladores. **No forma
parte de `files`**: el catálogo manual del usuario no se mezcla con él.

### 13.1 Configuración

```json
"devCatalog": {
  "enabled": true,
  "file": "top100-dev.json"
}
```

| Campo | Default | Regla |
| --- | --- | --- |
| `enabled` | `true` | Si es `false` no se carga el listado. |
| `file` | `top100-dev.json` | Ruta relativa a `config.json` (admite `%VAR%` y `~`). |

### 13.2 Formato del listado

Array de objetos con `id`, `name`, `wingetId` y `category`. Ejemplo:

```json
[
  { "id": "docker", "name": "Docker Desktop", "wingetId": "Docker.DockerDesktop", "category": "Contenedores" }
]
```

Validaciones: `id` único, `name` obligatorio y `wingetId` con formato
`Autor.Paquete` (admite `+`, como `Notepad++.Notepad++`). Un error en el
listado **no impide arrancar**: se registra como `WARN` y la ventana muestra el
motivo.

### 13.3 Instalación

- Solo con el motor **Winget** (`-Backend winget`): las entradas no tienen hash
  ni firma.
- `-Install <id>` acepta ids del catálogo propio y del listado; la resolución es
  única (`Resolve-CatalogFile`).
- Un id del listado con el motor Directo se omite con aviso y, si no se instala
  nada, el proceso termina con código 2.
- Los ids desconocidos terminan con código 2 antes de hacer cualquier cambio.

### 13.4 Interfaz

- Botón **Dev 100** en la pestaña *Instalar* y opción `-DevCatalog` al arrancar.
- Ventana con buscador, filtro por categoría, «Solo no instalados» y estado
  (Instalado / No instalado / En tu catálogo).
- El estado se obtiene con una sola llamada a `winget list` y no depende del
  idioma.

### 13.5 Iconos

- `Resources\DevIcons\<id>.png` (64×64) se lee del disco: **no requiere red**.
- Se generan con `tools\Update-DevIcons.ps1`, que usa la web oficial del
  manifiesto de winget y, si falla, `/favicon.ico` o servicios de favicon.
- `Resources\DevIcons\icon-sources.json` guarda respaldos manuales por id.
- Si un icono falta, la tarjeta muestra las iniciales.

### 13.6 Distribución

`top100-dev.json` y `Resources\DevIcons\` deben viajar junto al `.exe`.
`-SelfTest` avisa si el listado no se encuentra.

---

## 14. Perfiles de equipo (`profiles`)

Un perfil agrupa un modo de personalización y una lista de tweaks para
aplicarlos de una vez. Es **configuración**, no código: cualquier perfil nuevo
se declara en `config.json`.

### 14.1 Formato

```json
"profiles": [
  {
    "id": "lowend",
    "name": "Equipo de 4 GB",
    "description": "Para equipos con 4 GB de RAM y disco mecánico.",
    "personalization": "ultraminimal",
    "tweaks": [ "telemetry", "widgets", "gamebar" ]
  }
]
```

| Campo | Obligatorio | Regla |
| --- | --- | --- |
| `id` | Sí | Único, minúsculas. |
| `name` | No | Texto del botón. |
| `description` | No | Texto de ayuda. |
| `personalization` | No | Debe existir en `personalization.modes`. |
| `tweaks` | No | Cada id debe existir en `tweaks`; se aplican en ese orden (con `restorepoint` primero). |

Un perfil con un modo o un tweak inexistente **impide arrancar** (error de
validación), igual que el resto de la configuración.

### 14.2 Uso

```powershell
# Ver qué haría, sin tocar el sistema
.\ElvisLab.ps1 -Profile lowend -DryRun

# Aplicar (crea copia de personalización y guarda el estado previo de cada tweak)
.\ElvisLab.ps1 -Profile lowend

# Revertir: restaura la personalización y deshace los tweaks en orden inverso
.\ElvisLab.ps1 -UndoProfile lowend
```

> El parámetro real es `-DeviceProfile` (con alias `-Profile`) para no sombrear
> la variable automática `$PROFILE` de PowerShell.

En la GUI: pestaña *Ajustes* → **PERFIL DE EQUIPO** → botón del perfil y
**Revertir perfil**.

### 14.3 Perfil incluido: `lowend`

Pensado para equipos con 4 GB de RAM, gráficos integrados y **disco mecánico**:

- Modo `ultraminimal` (efectos al mínimo, barra compacta sin búsqueda, sin
  widgets ni Task View, miniaturas off, fondo negro).
- Tweaks de riesgo bajo: telemetría, historial de actividad, características de
  consumidor, optimización de entrega, widgets, apps en segundo plano, búsqueda
  web, Game Bar, consejos, recomendaciones de Inicio, Copilot, Edge en segundo
  plano, miniaturas y sensor de almacenamiento.
- **No** incluye `searchindex` ni `sysmain`: en un HDD la indexación y SysMain
  ayudan; desactivarlos empeora la experiencia. Quedan como tweaks manuales para
  equipos con SSD.
- No toca impresora, Bluetooth, Defender, Windows Update ni el archivo de
  paginación.

### 14.4 Medición

Al aplicar un perfil se registra en el log la memoria en uso y el número de
procesos antes y después, para comprobar el efecto real.
