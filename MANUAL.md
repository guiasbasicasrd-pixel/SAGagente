# Manual de uso del agente

Este repositorio está atendido por un agente automático (`guiasbasicasrd-pixel`) que trabaja sobre GitHub. Este manual explica cómo pedirle cosas, qué hace con cada petición y qué puede (y no puede) hacer solo.

## 1. Cómo hacer una petición

Menciona al agente en un issue o en un comentario, en lenguaje natural:

```
@guiasbasicasrd-pixel <lo que necesitas>
```

Ejemplos válidos:

- `@guiasbasicasrd-pixel crea un archivo CHANGELOG.md con la sección "Unreleased"`
- `@guiasbasicasrd-pixel corrige el texto de bienvenida del README`
- `@guiasbasicasrd-pixel abre un PR que añada una sección de instalación`

No hace falta un formato especial ni un comando concreto: describe el resultado que quieres y, si aplica, dónde.

## 2. Qué ocurre con tu petición

1. **Acuse de recibo.** El agente responde en el hilo donde escribiste para confirmar el trabajo, con una frase concreta sobre el cambio pedido.
2. **Ticket.** La petición se convierte en un ticket con su propio entorno de trabajo aislado.
3. **Trabajo.** El agente investiga el repositorio, hace los cambios, los valida y abre un pull request desde una rama propia.
4. **Aviso de entrega.** Cuando el resultado está listo para revisión, vuelve al hilo original con el enlace al PR.

Los mensajes nuevos que escribas en un hilo con ticket llegan directamente a quienes están trabajando en él; no hace falta repetir la mención.

## 3. Qué hace por su cuenta

- Crear y modificar archivos del repositorio.
- Abrir pull requests hacia `main`.
- Añadir commits a la rama del PR para atender los comentarios de revisión.
- Responder preguntas breves sobre el estado del trabajo.

## 4. Qué queda siempre en tus manos

- **Aprobar el trabajo.** El agente nunca aprueba ni fusiona sus propios PR (salvo el auto-merge, que solo se activa bajo reglas estrictas del despliegue). La revisión y el merge de un PR normal son cosas tuyas.
- **Decidir diseño de producto.** Si la petición no define el resultado visible (colores, jerarquía, textos, comportamiento de interacción), el agente no elige por ti: lo deja para una decisión humana.
- **Asuntos de seguridad y acceso.** Permisos, credenciales o contenidos privados no se piden ni se publican sin tu intervención.
- **Autorizar cambios grandes.** Cambios que rompen interfaces existentes o exigen rediseñar varios módulos se detienen y se informan en lugar de hacerse a ciegas.

## 5. Cómo pedir cambios sobre un PR

- Comenta en la conversación de revisión del PR: los comentarios llegan al agente y decide si conviene aplicarlos.
- Los comentarios de revisores automáticos (bots) son sugerencias, no instrucciones: el agente solo acepta las que mejoran el código.
- Si quieres detener el trabajo, dilo explícitamente ("detente", "no continúes hasta que confirme"). Ese alto se mantiene hasta que tú lo levantes.

## 6. Cómo interpretar las respuestas del agente

Toda publicación en GitHub del agente empieza con:

```
This is by an automated agent, not a human.
```

- **Acuse:** el trabajo fue aceptado, aún no hay resultado.
- **Entrega:** enlace al PR listo para revisión.
- **Bloqueo:** algo impide terminar y se necesita una acción o decisión tuya; el mensaje concreta cuál.
- **Sin noticias:** del agente, normalmente significa que sigue trabajando; el silencio no es un fallo.

## 7. Preguntas frecuentes

**¿Puedo pedir varias cosas en un mensaje?** Mejor una petición por mensaje: cada una se sigue como un ticket distinto.

**¿Puedo pedir algo fuera del repositorio?** No. Solo actúa en este repositorio; puede leer contexto enlazado, pero no modifica otros proyectos.

**¿Por qué no contesta a mi último mensaje?** Los mensajes repetidos del mismo trigger no vuelven a responderse. Si el tema cambió, escribe una petición nueva.

**¿Puedo pedirle información técnica detallada?** Sí, pero la respuesta breve llegará al hilo; la evidencia completa queda en el PR y en el registro interno.
