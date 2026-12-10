# Presentación Wayland por salida — Fase 5

Este prototipo **analiza**, pero no captura, realimentación de una ventana
sintética. Python 3.9 o posterior, sin dependencias; no conecta con Wayland,
no toma imágenes, no abre otras aplicaciones y no modifica el sistema.

```sh
python3 -B -m unittest -v
python3 -B presentacion.py prueba-presentacion.jsonl
```

La muestra es artificial y regenerable con
`python3 -B generar_fixture.py`. Debe producir tres intervalos válidos
(p50/p95/p99: 6/12/12 ms), un intervalo nominal tardío, un descarte y siete
presentaciones atribuibles a LCD. No es una medición del equipo.
El ensayo de regresión incluye cambios de frecuencia, épocas y feedback desconocido,
además de los casos inválidos originales.

## Estado de disponibilidad

En el host de preparación, `cc`, `pkg-config`, `kscreen-doctor` y la biblioteca
dinámica `libwayland-client0` están presentes. No se encontraron
`wayland-scanner`, `wayland-info`, `weston-simple-shm`,
`weston-presentation-shm`, ni entradas pkg-config para desarrollo
`wayland-client` y `wayland-protocols`. `kscreen-doctor` da topología y modos,
no eventos de presentación. No se instaló nada. No se abrió una ventana de
prueba ni se capturó contenido durante la ventana operativa de migración.

## Contrato JSONL v1

Una cabecera y una línea por actualización **resuelta**, en orden de envío,
tomadas de un único ensayo:

- Cabecera: `schema:1`, `output` (alias sin datos personales, por ejemplo
  `LCD`/ `EXT`), `nominal_millihz` entero (165 Hz = 165000 mHz), y booleanos
  `fixed_refresh`, `submit_clock_matches`.
- Línea común: `commit` consecutivo desde 1, `kind` igual a `presented` o
  `discarded`, `outputs` (lista de alias que describe atribución inequívoca;
  vacío si se desconoce, varios si no puede separarse), `output_epoch`
  (entero no decreciente), `submit_ns` (entero ns del reloj de la captura).
  La época avanza cada vez que cambia la pertenencia de la superficie a
  las salidas, cambia el modo o hay una discontinuidad de atribución, aunque
  la salida vuelva a su estado anterior entre dos commits.
- Solo `presented`: `presented_ns` (ns del reloj comunicado por el protocolo),
  `refresh_ns` (duración nominal en ns comunicada, 0 si no disponible),
  `seq` (contador combinado, 0 cuando no existe) y `flags` como lista
  de nombres del protocolo, sin inventar indicadores ausentes.
- Solo declarar `submit_clock_matches` tras medir `submit_ns` en la misma
  base de tiempo que el protocolo, inmediatamente alrededor del commit
  y envío efectivo; registrar la convención. Solo declarar
  `fixed_refresh` tras constatar salida en frecuencia fija; no inferirlo del
  perfil nominal ni de la ausencia de flags. Cabecera y asignación son
  evidencia del capturador, no afirmaciones que este analizador pueda
  verificar por sí solo.
- Al detener el ensayo, un resultado que sigue pendiente **no** es
  `discarded`: esperar de forma acotada a los feedbacks; si no se completa,
  invalidar la repetición y reportar cuántos faltaron fuera del analizador.
  No insertar, inventar ni omitir filas intermedias.

Los percentiles son de rango más próximo. Los intervalos se calculan entre
presentaciones consecutivas de la salida, sin cruzar descartes, atribución
ambigua, otra salida, ausencia de salida o cambio de época. El recuento
de intervalos >1,5 veces el periodo nominal es solo un **indicador de cadencia
de la aplicación**, no de fotogramas perdidos, ni de la causa de la demora.

`nominal_late_intervals_proxy` solo se publica como número si hay intervalos
y todas las presentaciones inequívocas de la salida acreditan una duración
`refresh_ns` positiva y compatible con el nominal fijo de la cabecera. La
comparación permite ±0,5 mHz por representación de frecuencia y ±1 ns por
representación del periodo. Si falta información (`refresh_ns = 0`) o hay
una duración incompatible, el indicador queda en `null` para el ensayo
completo, sin rechazar el JSONL v1 ni convertir ausencia de evidencia en
cambio de modo. La ausencia de flags no invalida por sí sola el nominal;
el contraste explícito con feedback VRR permanece. El cambio de época por
pertenencia no invalida el indicador cuando los periodos siguen concordando,
pero nunca se calcula un intervalo que cruce la frontera. Los percentiles
observados pueden contener intervalos de épocas separadas: no acreditan un
único modo si el indicador nominal queda suprimido.

Coordinación del contrato: #14 debe marcar una nueva época ante cambios de
frecuencia, resolución o escala; el productor decide si el ensayo debe
invalidarse por cambio de condiciones aunque el periodo no cambie. #17
hereda esa obligación de captura. #16 ha de conservar esta comprobación al
revalidarse sobre #11, no calcular otro umbral de cabecera sobre condiciones
mezcladas. No se resuelve aquí la atribución de la salida ni se retargetean
las PR derivadas.

Los descartes se cuentan por separado. Sin reloj común no hay latencia;
con reloj común se mide envío→presentación del búfer, no latencia de entrada
a fotones. El informe no incorpora títulos de ventanas, píxeles, EDID ni
identificadores de usuario.

## Próximo ensayo nativo (fuera de operación crítica)

1. Comprobar sesión Wayland, versión del compositor y modos con herramientas
   de solo consulta. No confundir disponibilidad del protocolo con uso del
   protocolo por el cliente.
2. En un cliente dedicado de superficie sintética (`xdg_toplevel` y búferes
   pequeños, limitados y reutilizados), solicitar `wp_presentation.feedback`
   antes de cada `wl_surface.commit`, empezar tras configurar y calentar,
   registrar los resultados ordenados por envío. Esperar con `poll` acotado
   o mecanismo equivalente, no sondear en bucle. Ante timeout o cierre,
   invalidar la repetición. Usar alias asignados internamente a las salidas,
   no sus datos de inventario. No retocar el compositor para obtener datos.
3. Probar por separado la pantalla interna y las externas: misma escena,
   tamaño, modo, efectos y condiciones. El operador ubica y confirma la
   ventana completamente contenida. El cliente observa `wl_surface.enter`
   y `leave`; en caso de discrepancia, transiciones o varias salidas, no
   acredita atribución inequívoca. Cinco ensayos breves de 10 s por condición,
   sin incluir calentamiento ni mezclar ventanas. Revisar p50/p95/p99 y
   cobertura antes de medir con una carga adicional, cuya ventana se
   coordina por separado.
4. Si el cliente se anima mediante callback de frame, separar el ritmo
   de envío de la cadencia de presentación. Si las condiciones de dos
   repeticiones difieren, no combinar sus muestras como un único ensayo.

KWin v6.6.7 upstream anuncia `wp_presentation` versión 2 y
`CLOCK_MONOTONIC`. Su implementación envía secuencia cero y no emite
`sync_output` en este camino; tampoco establece los flags de copia cero ni
de frecuencia fija/variable. No usar su ausencia como evidencia negativa.
Verificar la revisión instalada por si contiene cambios de distribución.
Ninguna de estas medidas por sí sola demuestra direct scanout, VRR activo
ni latencia de entrada. Las consultas de metadatos de pantallas tampoco.

Fuentes primarias: [protocolo Wayland](https://gitlab.freedesktop.org/wayland/wayland-protocols/-/blob/main/stable/presentation-time/presentation-time.xml),
[KWin v6.6.7, feedback](https://raw.githubusercontent.com/KDE/kwin/v6.6.7/src/wayland/presentationtime.cpp),
[KWin v6.6.7, compositor](https://raw.githubusercontent.com/KDE/kwin/v6.6.7/src/compositor.cpp).

### Extensión opcional de ritmo en la cabecera v1

Una traza v1 clásica no contiene estas etiquetas y conserva el informe anterior.
Una traza v1 etiquetada incluye **ambas** claves: `pacing` es `feedback` o `frame`;
`max_pending_feedbacks` es un entero (no booleano), exactamente 1 en `feedback`
y de 1 a 3 en `frame`, nunca superior al total de filas resueltas del ensayo
(`presented` y `discarded`, independientemente de su atribución).
Es el máximo observado por el capturador de feedbacks pendientes, no su límite
configurado; la traza no registra las transiciones suficientes para reconstruir
la ocupación exacta. La guarda es una condición necesaria, no una prueba
de que el pico declarado se observó.

El informe etiquetado añade esos dos metadatos,
`attributed_submit_interval_count` y `attributed_submit_intervals` (p50/p95/p99
en ms, o null sin intervalos). Son diferencias de `submit_ns` entre dos
filas consecutivas atribuidas inequívocamente a la salida, incluidos descartes
atribuibles; no cruzan cambios de época ni filas de otra salida, ambiguas o
sin salida. No son intervalos de presentación ni latencia de envío a presentación;
esos campos y el indicador nominal conservan su propio contrato.
La compatibilidad es unilateral: este analizador admite trazas clásicas y
etiquetadas; un analizador v1 anterior que exige la cabecera exacta rechaza
la ampliada. No se altera el esquema de las filas.
