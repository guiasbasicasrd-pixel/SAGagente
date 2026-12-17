# Contribuir a ElvisLab

Gracias por querer contribuir. Este proyecto se ejecuta como Administrador y modifica el sistema, así que la revisión prioriza seguridad, reversibilidad y claridad.

## Antes de empezar

- Lee `spec-seguridad.md`, `spec-operacion.md` y `spec.md`.
- No incluyas contraseñas, PFX, tokens, logs ni binarios personales.
- Para cambios de catálogo, usa `spec.md`; para cambios de comportamiento, actualiza la spec correspondiente.

## Entorno

- Windows 10/11.
- PowerShell 5.1 o superior.
- Opcional: PowerShell 7 para pruebas.
- Opcional: `ps2exe` para generar el `.exe`.

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
.\ElvisLab.ps1 -SelfTest
```

## Estilo

- Mantén el estilo de los módulos existentes: funciones en PascalCase con verbo aprobado, mensajes en español sin acentos en identificadores.
- No uses `Invoke-Expression` ni evalúes `config.json` como código.
- Las rutas y valores de configuración se tratan como datos.
- Añade comentarios solo donde expliquen una decisión no obvia.
- No dupliques lógica entre módulos; usa las funciones de `00-Core.ps1`.

## Pruebas

- Añade o actualiza pruebas en `tests\` cuando exista la infraestructura (ver `spec-calidad.md`).
- Como mínimo, ejecuta:

```powershell
.\ElvisLab.ps1 -SelfTest
.\ElvisLab.ps1 -Headless -Install <id> -NoTweaks -DryRun
.\ElvisLab.ps1 -Headless -ApplyOnly -Tweaks <id> -DryRun
```

- Los cambios de tweaks deben probar aplicar, reaplicar y deshacer.
- Los cambios de instalación deben probar `-DryRun` antes de una instalación real.

## Seguridad

- Toda descarga debe ser HTTPS y verificar hash y/o firma.
- No añadas entradas con `allowUnverified: true` sin justificarlo.
- No ejecutes desinstaladores interactivos por defecto.
- No añadas rutas UNC ni valores que se evalúen como código.
- Reporta vulnerabilidades según `SECURITY.md`, no en un issue público.

## Commits y DCO

- Un commit por cambio lógico.
- Mensajes claros en imperativo: `Añade verificación de hash al bootstrap`.
- Firma tus commits con el Developer Certificate of Origin:

```powershell
git commit -s -m "Añade verificación de hash al bootstrap"
```

El `Signed-off-by` certifica que puedes contribuir el código bajo la licencia del proyecto (`LICENSE`).

## Pull requests

- Describe el problema, la solución y las pruebas.
- Indica si cambia el catálogo, la seguridad o el comportamiento de una operación.
- Mantén el PR pequeño; separa refactor y funcionalidad.
- Actualiza `CHANGELOG.md` si el cambio es visible para el usuario.
