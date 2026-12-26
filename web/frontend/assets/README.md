# Recursos visuales de SIRA

- `sira-symbol.png`: símbolo sin texto y con transparencia, preparado a partir del logotipo oficial proporcionado por el equipo mediante la herramienta integrada de imágenes. Se conservan la gota azul oscuro, el ojo turquesa y los circuitos. La palabra SIRA y el nombre completo se muestran como texto HTML para mantener su legibilidad.
- `noto-sans-regular.woff2` y `noto-sans-bold.woff2`: Noto Sans, convertida de TTF a WOFF2 sin cambiar su diseño. Se sirve localmente para conservar la misma tipografía durante la grabación y sin depender de un servicio de fuentes externo. Licencia y atribuciones en `NotoSans-LICENSE.txt`.

## Instrucción utilizada para preparar el símbolo

Herramienta: `image_gen`, modo integrado, edición de la imagen adjunta con fondo transparente.

> Use case: background-extraction. Edit target: the official SIRA logo in the attached user image. Extract ONLY the upper emblem: the dark navy fuel drop containing the bright turquoise stylized eye and circuit tracks, retaining the tiny white highlight in the eye. Preserve the exact silhouette, eye geometry, circuit paths and colors of this existing official logo; do not redesign or add anything. Remove the pale rounded square behind it, its shadow, the entire white background and ALL lettering including SIRA and the expanded name. Actual transparent background, clean crisp edges, emblem centered and filling most of the canvas with a small even margin. Flat brand asset for web interface, no typography, no new symbols, no glow or new shadow.
