# PG-002 · Patrones de software medidos en el Slimbook

Fase 10. Cargas sintéticas pequeñas que convierten la investigación de coherencia de la [PR #19](https://github.com/CarlosUrda/Archivos-Configuracion/pull/19) en criterios de diseño. Son escenarios de laboratorio, no medidas de los proyectos operativos. Esta entrega no depende de que se fusione #19; no copia ni modifica sus pruebas ni sus resultados. No altera firmware, kernel, servicios, perfiles, montaje, red o configuración de aplicaciones.

## Reproducción

Linux con sysfs de topología, CPython 3, compilador C11 y pthread (ya disponibles en el Slimbook). Selecciona dos CPU de núcleos **físicos distintos** con el mismo L3 y línea de coherencia de 64 bytes; si no puede hacerlo, falla en vez de comparar otro caso sin advertirlo. C fija cada hilo a una CPU y la prueba Python limita el grupo de CPU sin fijar cada worker individual. No aplicar afinidad a cargas de producción por inferencia de este banco.

```sh
python3 -B prueba-patrones.py
timeout 15s env PYTHONDONTWRITEBYTECODE=1 python3 -B medir-patrones.py --repeticiones 5 > muestras.local.json
```

Ejecutar en una ventana sin operaciones sensibles. Compila en un temporal propio, genera datos deterministas, máximo dos trabajadores por ejecución. Se mantienen los mismos datos, se alterna orden directo/inverso y se comprueba la suma esperada **en cada caso**. Las medidas C incluyen creación y join de hilos en los cinco casos concurrentes; no incluyen compilación ni generación de datos. El cronómetro de Python excluye el primer envío al pool de procesos, medido aparte; incluye envío, ejecución y retorno de cada lote de trabajo. No hay una prueba de concurrencia multiproyecto, turbo sostenido, energía, frecuencia efectiva ni montaje. Evitar procesos de fondo para comparar repeticiones.

El selector busca el nivel 3 por el atributo `level` de sysfs, no por el número de índice. Sólo acepta CPU con dominio L3 y máscaras de hilos hermanos coherentes, y una línea de 64 B acreditada en ambas. `prueba-patrones.py` comprueba este contrato con topología simulada, sin ejecutar el banco.

## Observaciones de la tanda

09-12-2026 00:48:52 UTC. Slimbook Ryzen 7 5700U, Liquorix 7.3.6-1, compilador 15.2, CPython 3.14.4 con GIL activo. Cinco muestras por modo, unos tres segundos totales en esa tanda incluyendo orquestación y compilación. Resultados exactos y rangos en `muestras-patrones.json`. Tiempos medianos de pared; cinco observaciones permiten estimar escala y dispersión, no p95 fiable. La corrección del selector es posterior: no se repitió la tanda ni se revalidó retrospectivamente su topología.

| Caso | Mediana | Interpretación dentro de este banco |
|---|---:|---|
| C, 600 000 sumas atómicas sobre una sola dirección | 12,030 ms | Contención real por un único objeto compartido. |
| C, envíos atómicos por lote de 256 | 1,469 ms | El coste cae al reducir las transferencias, sin perder la suma final. |
| C, suma privada y reducción al join | 1,408 ms | Eliminar publicación intermedia y combinar sólo al final, si el contrato lo permite. |
| C, contadores separados lógicamente pero adyacentes | 5,517 ms | El falso compartido aparece aunque ningún hilo escriba en el objeto del otro. |
| C, contadores separados por una línea verificada | 2,137 ms | Menor tiempo (2,58× frente a adyacentes). No extrapolar a muchas estructuras con un coste grande de padding. |
| C, recorrer filas / columnas de matriz C row-major de 4 MiB | 0,664 / 14,466 ms | Mismo agregado, distinto orden de accesos. Localidad y optimizaciones del compilador, no una medición aislada de caché. |
| Python, dos tareas CPU puras en serial / hilos / procesos | 130,385 / 152,952 / 68,591 ms | El pool ya arrancado procesa el par en ~1,90 veces menos tiempo que serial; los hilos no mejoraron esta carga con GIL. |
| Python, primer envío con spawn, separado | 146,167 ms | En un uso único como éste, arranque + ventana de cómputo supera serial; considerar vida del pool. |
| Python, 256 llamadas IPC individuales / 8 llamadas con lotes de 32 | 42,336 / 1,430 ms | Menos mensajes y reducción en el trabajador; payload pickle de 3830 B frente a 887 B, sin envoltura del ejecutor. No mide ancho de banda de la tubería. |

Los cuatro totales independientes fueron 76 566 256 (contadores C), 133 816 358 (matriz C), 56 087 735 (CPU Python) y 8 570 496 (IPC). No se inferirá correlación causal de reloj a partir de estos tiempos. En C las variantes reales reutilizan enteros sin desbordamiento en el rango ensayado; el mismo principio aplicado a acumuladores de coma flotante necesita criterio de error compatible con reducción en otro orden.

## Catálogo de aplicación

| Patrón | Cuándo conviene | Coste o requisito | Evidencia necesaria antes de adoptarlo |
|---|---|---|---|
| **Acumulación privada + reducción** | Contadores de trabajo, sumas, histograma y estadísticas cuyo contrato sólo pide consolidación por lote. | Memoria por trabajador, fusionar resultados de forma determinista; la publicación intermedia deja de ser exacta e instantánea. | Comparar checksum con serial, huecos/duplicados y riesgo de overflow, probar reintentos y si el orden importa. No usar para saldo, exclusión o reserva autoritativa. |
| **Partición/alineación** | Escritores independientes que actualizan campos calientes en la misma línea; inspeccionar layout y tamaño de línea. | Padding aumenta memoria y tráfico en otros recorridos; invertir layout o reducir frecuencia puede ser mejor. | Reproducir carga controlada con una única variable, medir memoria y caché, confirmar que no hay compartición semántica. Los contadores del banco son volatile para forzar visitas, no recomendación de sincronización. |
| **Atómicas y publicación en lotes** | Se necesita un total agregado visible durante la ejecución pero hay tolerancia explícita al retardo. | Lotes aumentan latencia de visibilidad y requieren flush final. Atómica relaxed es válida aquí para la aritmética; no publica otros datos, no implementa exclusión y no es una recomendación general de orden de memoria. | Revisar contrato del lector, cancelación, último lote, consistencia y seguridad al fallo. Publicar estado con el protocolo de memoria que exija su semántica. |
| **Localidad** | Recorridos de matrices/columnas, agregados secuenciales y estructuras con acceso repetido. | Orden de efectos, algoritmo y layout pueden cambiar semántica; bloques o conversión compiten por capacidad. | Confirmar valores, independencia de orden y mejoras bajo dimensiones, calentamiento y patrón reales. Mirar compilador y vectorización antes de atribuir la ganancia únicamente a caché. |
| **Procesos frente a hilos** | CPU pura con GIL y tareas suficientemente gruesas, independientes y repetidas. Para I/O o extensiones que liberan GIL, probar hilos antes. | Spawn, importaciones, RAM privada, serialización, IPC, cancelación y reconciliación; no asumir copia cero ni reutilización universal. | Secciones equivalentes, medir cold/warm, memoria/latencia bajo carga de escritorio, estado de GIL y versión, sin transferir objetos arbitrarios no confiables. |
| **Lotes IPC** | Trabajos pequeños y reducibles o tramas que se pueden empaquetar por tamaño/tiempo. | Menos granularidad de reintento, mayor espera o memoria por lote; límites de tamaño y backpressure explícitos. | Comparar suma, orden y cardinalidad, simular interrupción de lote, medir coste de ida/vuelta y percentiles con carga adecuada. No tomar 32 como tamaño universal. |

Aplicación inicial recomendada: agregar telemetría y estadísticas no autoritativas por lotes, y evaluar núcleos dependientes de CPU sólo si una traza real confirma la carga. No convertir reservas, diarios, auditorías o estados operativos en contadores eventualmente consistentes. Diseño no aplicado a ningún proyecto.

Fuentes: [documentación Linux sobre falso compartido](https://docs.kernel.org/kernel-hacking/false-sharing.html), [Python concurrent.futures](https://docs.python.org/3/library/concurrent.futures.html), [Python multiprocessing](https://docs.python.org/3/library/multiprocessing.html), [documentación del GIL de CPython](https://docs.python.org/3/glossary.html#term-global-interpreter-lock).
