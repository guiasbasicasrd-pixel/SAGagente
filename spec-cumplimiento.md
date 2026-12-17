# Especificación de cumplimiento legal y comunidad

- **Proyecto:** ElvisLab
- **Versión de referencia:** `config.json` 1.8.1
- **Estado:** activa
- **Ámbito:** licencia, avisos de terceros, marcas, privacidad, seguridad y contribución
- **Relacionadas:** `spec-seguridad.md`, `spec-calidad.md`

> Esta especificación es una guía técnica y de producto. No sustituye la revisión de un abogado.

---

## 1. Objetivo

Que el proyecto pueda publicarse, adoptarse y reutilizarse sin ambigüedad legal, y que los usuarios sepan qué datos trata y cómo reportar problemas de seguridad.

Situación actual: no hay `LICENSE`, `SECURITY.md`, `PRIVACY.md`, `CHANGELOG.md`, `CONTRIBUTING.md` ni avisos de terceros. En un repositorio público, la ausencia de licencia implica “todos los derechos reservados” por defecto, lo que impide su adopción legal.

---

## 2. Alcance

### Dentro

- Licencia del código y de la documentación.
- Titularidad del copyright.
- Avisos de terceros y marcas.
- Privacidad y tratamiento de datos locales.
- Política de divulgación de vulnerabilidades.
- Normas de contribución.

### Fuera

- Licencias de los programas que ElvisLab instala (cada editor aplica la suya).
- Contratos con clientes o distribución corporativa.
- Registro de marca “ElvisLab”.

---

## 3. Decisiones

### 3.1 Licencia

- **Decisión:** MIT, por simplicidad y compatibilidad con el ecosistema PowerShell.
- Archivo `LICENSE` creado con titular `asechos` y año 2026.
- Alternativas si se prevé uso corporativo o patent risk:
  - **Apache-2.0**: concesión explícita de patentes y aviso de cambios.
  - **GPL-3.0**: copyleft fuerte; obliga a publicar modificaciones.
- La licencia debe ser única y estar enlazada desde `README.md`.

### 3.2 Titularidad

- El titular del copyright es **`asechos`**, la identidad pública del repositorio.
- Motivo: es estable, ya identifica al autor en GitHub y evita publicar un nombre legal si no se desea. MIT no exige una entidad jurídica.
- Los contribuyentes conservan la titularidad de sus aportes y los licencian bajo MIT mediante **DCO** (`git commit -s`); no se exige CLA.
- Si en el futuro hay una empresa titular o se busca máxima capacidad de ejecución legal, sustituir `asechos` por el nombre legal o la razón social y actualizar `LICENSE`, `NOTICE` y la política de contribución.

### 3.3 Terceros y marcas

- **WinUtil**: si se reutiliza código (no solo inspiración), conservar su aviso MIT y añadirlo a `NOTICE.md`.
- **Microsoft, Windows, winget, Microsoft Store**: uso nominativo. Incluir descargo: “ElvisLab no está afiliado, patrocinado ni respaldado por Microsoft”.
- **Editores de programas**: ElvisLab descarga instaladores oficiales; no los redistribuye. Cada instalador conserva su licencia.
- **ps2exe, Pester y PSScriptAnalyzer**: dependencias de build/desarrollo; revisar su licencia antes de distribuir binarios y añadir avisos si corresponde.
- No usar logos de terceros sin permiso.

### 3.4 Privacidad

- ElvisLab **no** recopila telemetría ni envía datos a servidores propios.
- Datos locales: `config.json`, logs, journal de instalación, copia de personalización y descargas temporales.
- Los instaladores de terceros, winget y Windows Update pueden contactar con sus propios servidores; se rigen por sus políticas.
- `PRIVACY.md` debe describir qué se guarda, dónde, para qué y cómo borrarlo.

### 3.5 Seguridad

- `SECURITY.md` con canal de reporte mediante **GitHub Security Advisories** del repositorio.
- No abrir issues públicos con detalles de vulnerabilidades.
- Objetivo de respuesta: acuse en 72 h, evaluación en 7 días, parche o mitigación en 90 días.
- Versiones soportadas: última release y anterior.

### 3.6 Exportación y criptografía

- No se implementa criptografía propia; se usan APIs de Windows (`Get-FileHash`, Authenticode, TLS del sistema).
- No hay cifrado de usuario ni gestión de claves más allá del certificado de firma.
- Si se distribuye en entornos regulados, revisar las reglas de exportación de software de firma.

---

## 4. Requisitos

| ID | Requisito | Estado |
| --- | --- | --- |
| RL-01 | `LICENSE` único y enlazado desde `README.md` | Creado (MIT, titular `asechos`) |
| RL-02 | `SECURITY.md` con canal privado y versiones soportadas | Creado |
| RL-03 | `PRIVACY.md` con datos locales y ausencia de telemetría | Creado |
| RL-04 | Descargo de no afiliación a Microsoft en `README.md` | Creado |
| RL-05 | `NOTICE.md` si se reutiliza código de terceros | Pendiente de revisión |
| RL-06 | `CHANGELOG.md` con cambios y riesgos por versión | Creado |
| RL-07 | `CONTRIBUTING.md` con DCO y estilo | Creado |
| RL-08 | `CODE_OF_CONDUCT.md` (Contributor Covenant) | Opcional |
| RL-09 | Revisión de licencias de dependencias de build | Pendiente |
| RL-10 | Fecha de “última revisión” en los documentos legales | Pendiente |

---

## 5. Documentos obligatorios

| Documento | Contenido mínimo |
| --- | --- |
| `LICENSE` | Texto completo de la licencia y titular. |
| `SECURITY.md` | Versiones soportadas, canal de reporte, alcance, plazos, conducta segura. |
| `PRIVACY.md` | Datos locales, finalidad, ubicación, retención, borrado, terceros. |
| `CHANGELOG.md` | Versión, fecha, cambios, correcciones de seguridad. |
| `CONTRIBUTING.md` | Requisitos, pruebas, DCO, estilo, revisión. |
| `NOTICE.md` | Avisos de terceros, si aplica. |
| `README.md` | Enlaces a licencia, privacidad, seguridad y descargo de marcas. |

---

## 6. Riesgos legales específicos

| Riesgo | Mitigación |
| --- | --- |
| Repositorio sin licencia | `LICENSE` MIT y enlace visible. |
| Código de WinUtil reutilizado sin aviso | Revisar y añadir `NOTICE.md` con MIT. |
| Uso de marcas de Microsoft | Descargo de no afiliación y uso nominativo. |
| Instalación silenciosa de software de terceros | El usuario elige; se muestran nombres y editores; no se redistribuyen binarios. |
| Logs con datos personales | `PRIVACY.md`, redacción y retención (ver `spec-seguridad.md` RS-08). |
| Vulnerabilidad publicada en issue | `SECURITY.md` y GitHub Advisories. |
| Contribución sin licencia clara | DCO en cada commit. |

---

## 7. Criterios de aceptación

- **CA-L01:** `LICENSE` existe, es válido y `README.md` lo enlaza.
- **CA-L02:** `SECURITY.md` indica un canal privado y versiones soportadas.
- **CA-L03:** `PRIVACY.md` enumera todos los archivos locales y afirma que no hay telemetría.
- **CA-L04:** `README.md` incluye el descargo de no afiliación a Microsoft.
- **CA-L05:** Si hay código de terceros, `NOTICE.md` conserva sus avisos.
- **CA-L06:** `CHANGELOG.md` tiene una entrada por release.
- **CA-L07:** `CONTRIBUTING.md` exige `git commit -s` (DCO).
- **CA-L08:** No se distribuyen binarios sin revisar las licencias de build.

---

## 8. Checklist de publicación

- [ ] `LICENSE` revisado y enlazado.
- [ ] `SECURITY.md` publicado.
- [ ] `PRIVACY.md` revisado.
- [ ] Descargo de marcas en `README.md`.
- [ ] `NOTICE.md` si hay código de terceros.
- [ ] `CHANGELOG.md` actualizado.
- [ ] `CONTRIBUTING.md` con DCO.
- [ ] Dependencias de build revisadas.
- [ ] Repositorio sin secretos ni binarios personales.
