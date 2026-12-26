# SIRA · Sistema visual

## Direction contract
**THESIS:** Un espacio de supervisión claro: la evidencia y las acciones tienen prioridad sobre la decoración.
**OWN-WORLD:** Usuarios que operan y presentan información en escritorio y móvil; modo claro predeterminado para leer y presentar; modo oscuro opcional para adaptar el brillo.
**PALETTE:** Fondo gris claro, paneles blancos y navegación azul profundo; superficies azul carbón en modo oscuro. Turquesa moderado para acciones y selección; ámbar y rojo exclusivos de advertencias y errores.
**TYPE:** Noto Sans local; títulos de 28 px, etiquetas de 13 px y datos de 14 px con cifras tabulares.
**STRUCTURE:** Navegación lateral agrupada, barra de contexto persistente, áreas de trabajo con filtros junto a sus resultados; navegación horizontal en móvil, como en el último commit. Resumen de cobro destacado en el flujo del operador.
**MOTION:** Se conserva el comportamiento visual del commit 87ad955, sin el rediseño posterior. El cambio de tema solo adapta colores; el refresco periódico mantiene la posición de lectura.

## Tokens
Modo claro: superficies #f3f6f9 / #ffffff / #f1f5f8, texto #142b3e, secundario #506375, acento #087c70. Modo oscuro: superficies #0b111b / #101b29 / #162333; texto #e8eef5, secundario #adbdcd, acento #55d6c1. Preferencia persistida en el navegador; claro por defecto. Bordes #304155, radio 12 px; espaciado 4, 8, 12, 16, 24, 32 px. Un solo sistema de controles para todas las pantallas.


## Panorama y operación
Se conserva la estructura existente y se agregan degradados discretos a superficies, cabecera y métricas en ambos temas. El dashboard abre con nueve gráficos del período: alertas por estado, propietarios, reglas, estaciones, inventario, actividad, vehículos, capacidades y referencia por categoría. Cada gráfico indica su alcance y unidad y enlaza al detalle; no se mezclan unidades. Las fotos de vehículos son referencias de categoría, compartidas entre estaciones, y nunca representan una identificación fotográfica del vehículo real. Las instrucciones extensas se sustituyen por etiquetas breves de período, alcance y corte.
