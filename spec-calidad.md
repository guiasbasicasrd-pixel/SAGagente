# Especificación de calidad, pruebas y release

- **Proyecto:** ElvisLab
- **Versión de referencia:** `config.json` 1.8.1
- **Estado:** activa
- **Ámbito:** validación estática, pruebas automatizadas, integración continua y publicación reproducible
- **Relacionadas:** `spec.md`, `spec-seguridad.md`, `spec-cumplimiento.md`

---

## 1. Objetivo

Evitar regresiones en un proyecto PowerShell/WinForms que se ejecuta como Administrador, y garantizar que cada release sea reproducible, verificable y rastreable.

Situación actual: hay `config.schema.json`, `tests\Unit` y `tests\Integration` (Pester 5), `PSScriptAnalyzerSettings.psd1` y CI en `.github\workflows\ci.yml`. `-SelfTest` sigue siendo la comprobación de entorno y red.

---

## 2. Alcance

### Dentro

- Validación de sintaxis y estilo de todos los `.ps1`.
- Esquema de `config.json`.
- Pruebas unitarias de funciones puras.
- Pruebas de integración con `-DryRun` y mocks.
- Pruebas negativas de seguridad.
- Pipeline de CI y checklist de release.
- Sincronización de versión y hashes de artefactos.

### Fuera

- Pruebas de interfaz con UI Automation (fase posterior).
- Pruebas en máquinas virtuales con Windows real (fase posterior).
- Certificación de Microsoft Store.

---

## 3. Requisitos

### RC-01 — Esquema de configuración

- **Prioridad:** P0
- Crear `config.schema.json` (JSON Schema Draft 2020-12) que cubra:
  - raíz: `appName`, `version`, `logDirectory`, `build`, `uninstall`, `files`, `shortcuts`, `tweaks`, `personalization`;
  - `files[]`: campos y tipos de `spec.md` §5.2;
  - `tweaks[]`: campos comunes y variantes por `type`;
  - `personalization.modes[]`.
- Validar el esquema en `Read-ConfigFile` y en CI.
- Los errores deben indicar la ruta del campo (`files[3].sha256`).
- Los campos desconocidos generan advertencia, no error (compatibilidad).

### RC-02 — Análisis estático

- **Prioridad:** P0
- `PSScriptAnalyzer` con un `PSScriptAnalyzerSettings.psd1` versionado.
- Reglas mínimas: errores de parser, `PSAvoidUsingInvokeExpression`, `PSAvoidUsingWriteHost` solo en scripts de usuario, `PSUseApprovedVerbs`, `PSAvoidUsingPlainTextForPassword`.
- El pipeline falla con errores de severidad `Error`; las advertencias se revisan.

### RC-03 — Pruebas unitarias

- **Prioridad:** P0
- Framework: **Pester 5**.
- Cobertura mínima de funciones puras:

| Función | Casos |
| --- | --- |
| `Expand-ConfigPath` | `%VAR%`, `~`, `~\sub`, literal `$(...)`, cadena vacía |
| `Convert-RegistryValue` | DWord, QWord, String, Binary (espacios, comas, continuo, `0x`, impar, no hex) |
| `ConvertTo-UndoSpec` | default `remove`, `set`, acción inválida, kind inválido |
| `Resolve-LocalPath` | ruta absoluta, relativa, proveedor de registro, UNC |
| `Split-UninstallCommandLine` | comillas, sin comillas, solo ejecutable |
| `Get-ProgramMatchRule` | nombre por defecto, límite de palabra, regex inválida |
| `Get-WingetUpgradeCount` | 0, 3, salida multilínea |
| `ConvertFrom-PersonalizationBinary` | hex con espacios, `byte[]`, nulo |
| `Read-ConfigFile` | config mínima, duplicados, sha256 inválido, tweak sin path |

### RC-04 — Pruebas de integración

- **Prioridad:** P1
- `-Headless -DryRun` con `Invoke-WebRequest`/`Invoke-HttpDownload` mockeados.
- Aplicar y deshacer un tweak de registro en una clave temporal `HKCU:\Software\ElvisLabTest`.
- Crear un acceso directo en una carpeta temporal.
- Verificar estados de progreso (`progress.json`) y códigos de salida.
- No tocar `HKLM`, servicios reales ni `explorer.exe`.

### RC-05 — Pruebas negativas de seguridad

- **Prioridad:** P0
- Implementar la tabla de `spec-seguridad.md` §8.
- Cada caso debe fallar de forma controlada y registrar un mensaje claro.
- Prohibido que una prueba requiera Administrador para validar una entrada maliciosa.

### RC-06 — Integración continua

- **Prioridad:** P0
- GitHub Actions, `windows-latest`.
- Matriz: Windows PowerShell 5.1 y PowerShell 7.x (los módulos deben cargar en ambos; si no, documentar la limitación).
- Pasos:
  1. checkout;
  2. instalar Pester y PSScriptAnalyzer;
  3. validar sintaxis con `Parser::ParseFile`;
  4. `Invoke-ScriptAnalyzer`;
  5. validar `config.json` contra el esquema;
  6. `Invoke-Pester -CI`.
- Sin secretos en el workflow.
- Sin pruebas que dependan de red o de programas instalados.

### RC-07 — Versión única

- **Prioridad:** P1
- `config.version` es la fuente de verdad.
- `-Build` usa `$Config.version` para `version` de ps2exe; si no es convertible a `System.Version`, error claro.
- El `-SelfTest` muestra la versión de `config.json` y la del `.exe` si existe.
- El changelog y el tag usan la misma versión.

### RC-08 — Build reproducible y artefactos

- **Prioridad:** P1
- `-Build` debe ser determinista en lo posible: mismo manifiesto, mismo orden, sin rutas absolutas en el bundle.
- `tools\Build-Package.ps1` genera `ElvisLab.zip` y `ElvisLab-portable.zip`.
- Cada artefacto publica SHA256 en el release.
- `ps2exe` se fija a una versión documentada.
- Los binarios no se versionan en el repositorio.

### RC-09 — Checklist de release

- **Prioridad:** P1
- Ver §7.

### RC-10 — Higiene del repositorio

- **Prioridad:** P2
- Sin contraseñas, PFX ni certificados privados.
- Sin logs, descargas ni `dist\` versionados.
- `.gitignore` cubre `dist\`, `*.pfx`, `*.log`, `*.zip` y temporales.
- `ElvisLab.exe` y `ElvisLab.exe.config` no se actualizan a mano.

---

## 4. Estructura propuesta

```
tests\
  Unit\            # Pester, funciones puras
  Integration\     # DryRun, HKCU temporal, accesos directos
  Security\        # casos negativos
config.schema.json
PSScriptAnalyzerSettings.psd1
.github\workflows\ci.yml
```

Convenciones:

- Un archivo `*.Tests.ps1` por módulo.
- `BeforeAll` importa los módulos con `Set-ExecutionPolicy -Scope Process Bypass`.
- Los tests no usan `Write-Host`; usan `Should`.
- Los tests de registro limpian en `AfterAll`.

---

## 5. Matriz de pruebas

| Área | Tipo | Casos clave |
| --- | --- | --- |
| Config | Unitaria | JSON válido/inválido, defaults, duplicados, tipos |
| Rutas | Unitaria | `%VAR%`, `~`, UNC, literal con `$()` |
| Registro | Unitaria/integración | Binary, undo `set`/`remove`, valor `optional` |
| Tweaks | Integración | aplicar, reaplicar, deshacer, servicio inexistente |
| Instalación | Integración | DryRun, hash válido/incorrecto, timeout, `wingetOnly` |
| Inventario | Unitaria | regla por defecto, regex, protector, versión de winget |
| Desinstalación | Unitaria | MSI, EXE, intérprete bloqueado, `HKCU` |
| Bootstrap | Seguridad | HTTP rechazado, hash ausente, fallback |
| Build | Release | versión, bundle, firma, hashes |
| GUI | Manual | teclado, DPI, cancelar, errores |

---

## 6. Criterios de aceptación

- **CA-C01:** El pipeline falla si un `.ps1` no parsea.
- **CA-C02:** El pipeline falla si `config.json` no cumple el esquema.
- **CA-C03:** Las pruebas unitarias cubren todas las funciones de la tabla RC-03.
- **CA-C04:** Las pruebas de integración no modifican `HKLM` ni servicios reales.
- **CA-C05:** Los casos negativos de seguridad pasan en CI.
- **CA-C06:** La versión del `.exe` coincide con `config.version`.
- **CA-C07:** Cada ZIP y `.exe` publicado tiene hash SHA256.
- **CA-C08:** El release se puede reconstruir desde el tag con los pasos documentados.

---

## 7. Checklist de release

- [ ] `config.version` actualizado.
- [ ] Changelog con cambios y riesgos.
- [ ] `git tag` con la misma versión.
- [ ] CI en verde en Windows PowerShell 5.1 y PowerShell 7.
- [ ] `-SelfTest` en un equipo limpio.
- [ ] `-Build` y firma correctos.
- [ ] `ElvisLab.zip` y `ElvisLab-portable.zip` generados.
- [ ] SHA256 de cada artefacto calculado y publicado.
- [ ] Notas de release con requisitos, limitaciones y cambios de seguridad.
- [ ] Sin secretos ni binarios en el repositorio.

---

## 8. Roadmap

| Orden | Acción |
| --- | --- |
| 1 | Añadir `config.schema.json` y validación en `Read-ConfigFile` |
| 2 | Añadir Pester y los tests unitarios de la tabla RC-03 |
| 3 | Añadir `PSScriptAnalyzerSettings.psd1` y el workflow de CI |
| 4 | Añadir pruebas de integración con `-DryRun` y HKCU temporal |
| 5 | Sincronizar versión de build con `config.version` |
| 6 | Publicar hashes de artefactos y checklist de release |
