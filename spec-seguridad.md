# Especificación de seguridad y modelo de confianza

- **Proyecto:** ElvisLab
- **Versión de referencia:** `config.json` 1.8.1
- **Estado:** activa
- **Ámbito:** cadena de suministro, configuración, elevación, ejecución de instaladores/desinstaladores, firma y registro
- **Relacionadas:** `spec.md`, `spec-calidad.md`, `spec-operacion.md`, `spec-cumplimiento.md`

---

## 1. Objetivo

Definir el modelo de confianza y los controles mínimos para que ElvisLab pueda ejecutar instaladores y tweaks como Administrador sin convertirse en una vía de escalada de privilegios ni en un vector de cadena de suministro.

Regla base: **todo lo que viene de fuera del binario (config, ZIP, instalador, registro, red) se trata como no confiable hasta verificarlo.**

---

## 2. Alcance

### Dentro

- Bootstrap remoto (`web\Install-ElvisLab.ps1`).
- Lectura y uso de `config.json`.
- Elevación y relanzamiento.
- Descarga, verificación y ejecución de instaladores.
- Inventario y desinstalación.
- Firma del `.exe`, certificados y secretos de build.
- Logs y datos locales.

### Fuera

- Seguridad del sistema operativo anfitrión.
- Seguridad de los instaladores de terceros más allá de su verificación.
- Protección contra un Administrador malicioso (no es un límite de seguridad).
- Antivirus/EDR del equipo.

---

## 3. Activos y límites de confianza

| Activo | Confianza | Nota |
| --- | --- | --- |
| `ElvisLab.ps1` / `modules\*.ps1` / `ElvisLab.exe` | Confiable si está firmado o el hash coincide | Ver RS-09 |
| `config.json` | **No confiable** | Vive en `%LOCALAPPDATA%` y es escribible por el usuario |
| ZIP del bootstrap | **No confiable** hasta verificar | Ver RS-03 |
| Instaladores descargados | **No confiables** hasta hash/firma | Ver RS-05 |
| Claves de registro leídas | **No confiables** | Especialmente `HKCU` |
| `UninstallString` / `QuietUninstallString` | **No confiables** | Ver RS-06 |
| Certificado de firma y PFX | Secreto | Ver RS-07 |
| Logs | Dato local sensible | Ver RS-08 |

**Límite crítico:** la app se ejecuta con token de Administrador mientras lee un archivo que el usuario puede modificar. Cualquier evaluación de ese archivo como código es una escalada usuario → Administrador.

---

## 4. Modelo de amenazas

| ID | Amenaza | Vector | Control | Estado |
| --- | --- | --- | --- | --- |
| T-01 | Ejecución de código desde `config.json` | `logDirectory`, `installedPath`, `icon`, `path` con `$(...)` | RS-01 | **Mitigado** |
| T-02 | Paquete alterado o servido por HTTP | `-PackageUrl`, MITM, DNS | RS-02, RS-03 | Parcial |
| T-03 | Release comprometido | ZIP de `master` o asset sin hash | RS-03, RS-09 | Pendiente |
| T-04 | Instalador malicioso | URL comprometida, editor suplantado | RS-05 | Parcial |
| T-05 | Desinstalador malicioso | Entrada `HKCU\...\Uninstall` | RS-06 | Pendiente |
| T-06 | Abuso del certificado autofirmado | Clave privada o `Root` inseguro | RS-07 | Pendiente |
| T-07 | Fuga de datos en logs | Rutas, comandos, salida de winget | RS-08 | Pendiente |
| T-08 | Escalada por superficie elevada | GUI completa como Administrador | RS-04 | Pendiente |
| T-09 | Config gigante o malformada | Denegación de servicio / parseo lento | RS-10 | Pendiente |
| T-10 | Fuga NTLM por rutas UNC | `icon`/`target` apuntando a `\\host\share` | RS-10 | Pendiente |
| T-11 | Dependencia de build comprometida | `ps2exe` sin versión fija | RS-09 | Pendiente |

---

## 5. Requisitos

### RS-01 — No evaluar `config.json` como código

- **Prioridad:** P0
- **Estado:** implementado en `modules\00-Core.ps1`.
- Solo se expanden variables de entorno `%VAR%` y el prefijo `~`.
- Prohibido `InvokeCommand.ExpandString`, `Invoke-Expression`, `[scriptblock]::Create` o `iex` sobre valores de configuración.
- Los valores se usan como datos: rutas, nombres, URLs, números.

### RS-02 — Bootstrap solo por HTTPS

- **Prioridad:** P0
- **Estado:** implementado en `web\Install-ElvisLab.ps1`.
- Una URL `http://` se rechaza con error explícito.
- Solo se admite `https://` o una ruta local explícita.
- No se aceptan esquemas `file:`, `ftp:`, ` javascript:` ni rutas UNC.

### RS-03 — Integridad del paquete del bootstrap

- **Prioridad:** P0
- **Estado:** implementado.
- Todo ZIP remoto debe verificarse **antes** de `Expand-Archive` y de `Unblock-File`.
- Mecanismo mínimo: `-PackageSha256` o `ELVISLAB_PACKAGE_SHA256`; si la URL es remota y no hay hash, abortar salvo `-AllowUnverifiedPackage`.
- El release debe publicar `ElvisLab.zip.sha256`.
- La caída automática a `master` deja de ser predeterminada; requiere `-AllowMasterFallback`.
- El bootstrap debe mostrar origen y hash antes de ejecutar.

### RS-04 — Elevación de mínimo privilegio

- **Prioridad:** P0
- **Estado:** implementado.
- La interfaz y las lecturas (inventario, estado, logs) se ejecutan **sin** elevación: `ElvisLab.ps1` ya no relanza la app entera.
- Solo se eleva la operación concreta: los trabajos (`Start-ElvisJob` usa `-Verb RunAs` si el proceso no es administrador) y las acciones de sistema (`Invoke-ElevatedSystemAction`).
- El proceso elevado revalida la petición contra una allowlist (`Invoke-SystemActionMain`): `network-reset`, `scan-corruption`, `power-ultimate-on`, `power-ultimate-off`, `temp-clean` y `dns-set` con proveedor validado. Cualquier otro valor termina con código 2.
- La configuración usada por el proceso elevado se valida de nuevo (`Read-ConfigFile`) antes de actuar.
- Alternativa admitida: firmar el `config.json` central y verificar la firma antes de elevar, manteniendo la validación de datos.

### RS-05 — Verificación de instaladores

- **Prioridad:** P0
- **Estado:** implementado (hash, firma, whitelist de extensiones y allowUnverified restringido).
- `source` siempre HTTPS.
- Cada entrada debe tener `sha256` y/o `publisher`.
- `allowUnverified: true` solo se admite en entradas `wingetOnly` o con revisión explícita documentada.
- Si hay `publisher`, se exige Authenticode `Valid` y coincidencia exacta de CN/O.
- Si el hash no coincide y hay firma válida, se acepta con advertencia; si no hay firma, se aborta.
- El archivo se mantiene bloqueado entre verificación y ejecución (ya implementado).
- Lista de bloqueo: instaladores con extensión distinta de `.exe`/`.msi` no se ejecutan por el motor Directo.

### RS-06 — Guardarraíles de desinstalación

- **Prioridad:** P1
- **Estado:** implementado (`scopeDefault`, `protectPatterns`, bloqueo de interpretes y de HKCU elevado).
- Por defecto solo se desinstalan entradas del catálogo.
- El modo “todo el inventario” exige confirmación explícita y muestra nombre, editor y versión.
- En modo elevado **no** se ejecutan entradas de `HKCU`.
- Se rechazan `UninstallString` cuyo ejecutable sea un intérprete (`cmd`, `powershell`, `pwsh`, `wscript`, `cscript`, `mshta`) o esté en una ruta escribible por el usuario (`%LOCALAPPDATA%`, `%TEMP%`) salvo allowlist.
- Si hay `publisher`, se verifica la firma del desinstalador cuando sea posible.
- Nunca se lanza un desinstalador interactivo con `allowInteractiveFallback=false` (ya implementado).

### RS-07 — Firma y secretos de build

- **Prioridad:** P1
- **Estado:** implementado.
- Prohibido añadir automáticamente el certificado autofirmado a `Root` (ni `CurrentUser` ni `LocalMachine`).
- Como máximo, `TrustedPublisher` y solo con `build.trustSelfSigned = true` (nuevo, por defecto `false`).
- La contraseña del PFX no se guarda en `config.json`: se lee de `ELVISLAB_PFX_PASSWORD`, de un prompt seguro o de DPAPI.
- `build.sign = true` sigue siendo el valor recomendado; el timestamp es obligatorio en releases públicos.
- Para producción se recomienda un certificado de un CA público o Azure Trusted Signing.

### RS-08 — Logs y privacidad

- **Prioridad:** P2
- **Estado:** implementado.
- No se registran contraseñas, tokens, cabeceras `Authorization` ni el contenido de `pfxPassword`.
- Se redactan rutas de usuario cuando sea posible (`%USERPROFILE%` → `%USERPROFILE%`).
- Retención por defecto: 30 días; el usuario puede borrar logs desde la app.
- El log es local, con ACL del usuario; no se envía a ningún servidor.

### RS-09 — Integridad de release y versión

- **Prioridad:** P1
- **Estado:** implementado.
- `config.version` es la única fuente de verdad; el build usa esa versión (hoy `ElvisLab.exe` declara `1.6.0.0`).
- El release publica hashes SHA256 de `ElvisLab.zip`, `ElvisLab-portable.zip` y `ElvisLab.exe`.
- `ps2exe` se fija a una versión concreta en la documentación de build.
- Los binarios no se versionan en el repositorio; se adjuntan al release.

### RS-10 — Endurecimiento de configuración

- **Prioridad:** P1
- **Estado:** implementado.
- Esquema JSON validado antes de usar la config (ver `spec-calidad.md`).
- Tamaño máximo: 2 MB; profundidad máxima razonable; error claro si se supera.
- `wingetId`: `^[A-Za-z0-9._-]+$`.
- `badgeColor`: `^#[0-9A-Fa-f]{6}$` o vacío.
- `destination`: solo nombre de archivo (ya implementado).
- Rutas UNC (`\\host\share`) rechazadas en `icon`, `target`, `installedPath`, `alternatePaths`, `logDirectory`, `backupFile` salvo `allowUncPaths: true`.
- Campos desconocidos: advertencia en `-SelfTest`; no bloqueo (compatibilidad futura).

---

## 6. Controles por flujo

### Bootstrap

1. Validar esquema de URL → solo HTTPS o ruta local.
2. Descargar a temporal con nombre aleatorio.
3. Verificar SHA256/firma del ZIP.
4. Extraer a staging; localizar `ElvisLab.ps1`.
5. Copiar a `%LOCALAPPDATA%\ElvisLab\app-*`.
6. Ejecutar con `-ExecutionPolicy Bypass` solo tras verificar.
7. Limpiar temporales en `finally`.

### Configuración

1. Leer con límite de tamaño.
2. Validar JSON + esquema.
3. Normalizar sin evaluar cadenas.
4. Rechazar rutas UNC y campos peligrosos.
5. Pasar solo datos a las funciones de ejecución.

### Instalación

1. HTTPS + hash/firma.
2. Bloqueo del archivo verificado.
3. Ejecución con argumentos del catálogo, nunca de la salida de red.
4. Timeout y `taskkill /T`.
5. Verificación posterior de `installedPath`.
6. Journal con id y backend.

### Desinstalación

1. Resolver plan (winget → MSI → EXE).
2. Filtrar protegidos y `HKCU` en modo elevado.
3. Confirmar lote.
4. Ejecutar con timeout.
5. Verificar que la entrada desapareció.

### Tweaks

1. Validar tipo, ruta y valores.
2. Aplicar con reintentos.
3. Releer el valor para confirmar.
4. Registrar antes/después.
5. Undo declarado o documentado como no reversible.

### Firma

1. Obtener certificado (PFX/thumbprint/autofirmado).
2. Firmar con SHA256 + timestamp.
3. Verificar `Status = Valid`.
4. No tocar `Root`.
5. Registrar huella y sujeto.

---

## 7. Criterios de aceptación

- **CA-S01:** `Expand-ConfigPath '$(2+2)'` devuelve el literal `$(2+2)` y no ejecuta nada.
- **CA-S02:** `-PackageUrl 'http://...'` se rechaza con error.
- **CA-S03:** Un ZIP remoto sin hash se rechaza salvo `-AllowUnverifiedPackage`.
- **CA-S04:** Una config inválida muestra un error de esquema con ruta de campo.
- **CA-S05:** Abrir la GUI sin elevación no permite ejecutar instaladores ni tweaks.
- **CA-S06:** El modo elevado ignora entradas de desinstalación de `HKCU`.
- **CA-S07:** `-Build` no añade el certificado a `Root`.
- **CA-S08:** Los logs no contienen `pfxPassword`, tokens ni cabeceras de autorización.
- **CA-S09:** La versión del `.exe` coincide con `config.version`.
- **CA-S10:** Cada artefacto de release tiene hash publicado.

---

## 8. Pruebas negativas

| Caso | Entrada | Resultado esperado |
| --- | --- | --- |
| Inyección en config | `logDirectory: "$(Start-Process calc)"` | Se trata como ruta literal; no se ejecuta |
| URL insegura | `-PackageUrl http://host/app.zip` | Error antes de descargar |
| ZIP alterado | Hash distinto | Error antes de extraer |
| Instalador sin verificación | Sin hash ni publisher y `allowUnverified=false` | Error antes de ejecutar |
| Editor incorrecto | Firma de otro CN/O | Error de firma |
| Desinstalador intérprete | `powershell -enc ...` | Bloqueado |
| Entrada HKCU elevada | `HKCU\...\Uninstall` | Omitida en modo elevado |
| Config enorme | > 2 MB | Error de tamaño |
| Ruta UNC | `icon: "\\\\host\\share\\a.ico"` | Rechazada por defecto |

---

## 9. Roadmap

| Orden | Acción | Archivos |
| --- | --- | --- |
| 1 | ~~Quitar `ExpandString`~~ | `modules\00-Core.ps1` (hecho) |
| 2 | ~~Rechazar `http://` en bootstrap~~ | `web\Install-ElvisLab.ps1` (hecho) |
| 3 | Hash/firma del ZIP y fin del fallback silencioso a `master` | `web\Install-ElvisLab.ps1`, `tools\Build-Package.ps1` |
| 4 | Separar GUI y operaciones elevadas | `ElvisLab.ps1`, `modules\98-Elevation.ps1`, `modules\80-Gui.ps1` |
| 5 | Guardarraíles de desinstalación | `modules\25-Inventory.ps1` |
| 6 | Firma: no `Root`, secreto fuera de config | `modules\95-Build.ps1`, `modules\10-Config.ps1` |
| 7 | Esquema, límites y rutas UNC | `config.schema.json`, `modules\10-Config.ps1` |
| 8 | Logs con redacción y retención | `modules\00-Core.ps1` |
| 9 | Versión única y hashes de release | `modules\95-Build.ps1`, `tools\Build-Package.ps1` |
