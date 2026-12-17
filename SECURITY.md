# Política de seguridad

> Última revisión: 2026-11-13

## Versiones soportadas

| Versión | Soporte |
| --- | --- |
| Última release (`1.8.x` o superior) | Sí |
| Release anterior | Sí, solo correcciones críticas |
| Versiones antiguas | No |

## Cómo reportar una vulnerabilidad

No abras un issue público con detalles de seguridad.

Usa **GitHub Security Advisories** del repositorio:

<https://github.com/guiasbasicasrd-pixel/SAGagente/security/advisories/new>

Incluye, si es posible:

- versión de ElvisLab y de Windows;
- componente afectado (bootstrap, configuración, instalación, tweaks, inventario, build);
- pasos para reproducir;
- impacto esperado;
- prueba de concepto mínima, sin datos personales.

## Qué entra en el alcance

- Ejecución de código o escalada de privilegios.
- Bypass de la verificación de instaladores (SHA256/firma).
- Manipulación del bootstrap o de los paquetes de release.
- Ejecución elevada a través de `config.json` o del inventario.
- Exposición de secretos en logs o artefactos.
- Debilidades en la firma del `.exe` o en la gestión de certificados.

## Qué queda fuera

- Problemas que requieren un Administrador ya comprometido.
- Vulnerabilidades de los instaladores de terceros (repórtalas a su editor).
- Configuraciones deliberadamente inseguras documentadas (`allowUnverified`, `build.trustSelfSigned`).
- Ataques de denegación de servicio locales sin impacto de seguridad.

## Plazos orientativos

- Acuse de recibo: 72 horas.
- Evaluación inicial: 7 días.
- Corrección o mitigación: 90 días, coordinando la divulgación contigo.

## Divulgación

- Se publicará un aviso en GitHub Security Advisories y una entrada en `CHANGELOG.md`.
- Se acreditará al reportero si lo desea.
- No hay programa de recompensas.

## Buenas prácticas para usuarios

- Descarga ElvisLab solo desde el repositorio oficial.
- Revisa `config.json` antes de añadir programas o tweaks.
- No ejecutes URLs de terceros con `irm ... | iex`.
- Mantén Windows y winget actualizados.
