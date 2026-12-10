# Separar el ritmo de envío de la entrega de feedback

El modo original (sin `--ritmo`) y el control explícito `--ritmo feedback`
esperan un callback de frame y el resultado del feedback anterior.
El experimental `--ritmo frame` continúa tras el callback de frame y con
un búfer libre, sin esperar **cada** resultado, pero mantiene un techo de
tres feedbacks en curso. Ambos usan la misma ventana, dos búferes y la misma
visualización sintética. No es un modo de envío en bucle sin control.
La prueba se invalida si hay feedback sin resolver al terminar su espera,
cambio de modo nominal o desaparición de una interfaz/salida.

Las dos variantes explícitas incluyen el modo y el máximo de pendientes
observado en el encabezado JSONL. Procesarlas con el analizador actualizado:
conserva compatibilidad con los registros originales sin etiquetas. Los
envíos se conservan en su orden original aunque los resultados lleguen fuera
de orden. El informe compara intervalos entre envíos consecutivos del mismo
tramo atribuible y entre presentaciones consecutivas, además de los descartes
y la latencia envío→presentación. Un descarte interrumpe el tramo de
presentaciones, pero no necesariamente el de envíos. No mezclar trazas con
modos de ritmo diferentes como una sola serie.

La espera de frame es un permiso del compositor para dibujar, **no** confirma
que se haya presentado un fotograma. Una mejora solo de los intervalos de
envío evidencia limitación del cliente o de la devolución de feedback; no
implica mejora visual del escritorio si la presentación o sus descartes no
mejoran. La latencia puede aumentar al crecer la tubería. Un pico de tres
pendientes significa que el techo se alcanzó al menos una vez, no cuántas
veces limitó los envíos; el experimento no mide el máximo del compositor.
Un resultado negativo también es útil. Consulte [Wayland, wl_surface.frame](https://wayland.freedesktop.org/docs/html/apa.html#protocol-spec-wl_surface)
y [presentation-time](https://gitlab.freedesktop.org/wayland/wayland-protocols/-/blob/1.47/stable/presentation-time/presentation-time.xml).

## Prueba real posterior en tres pantallas (fuera de operación crítica)

1. Identificar con `kscreen-doctor -o` los tres conectores y sus modos; asignar
   alias separados como LCD, EXT-A, EXT-B. No exportar EDID, nombres privados
   o identificadores del monitor. No cambiar modos: 165 y 60 Hz son ejemplos
   de periodos nominales de 6,06 y 16,67 ms; validar cada ensayo. Mantener
   estándar brillo, escala, efectos, escena, puerto, contenido de otras
   pantallas, energía y estado VRR. Si VRR no se descarta, no usar modo
   nominal para estimar intervalos tardíos y registrar incertidumbre.
2. En un único ensayo, situar completamente la ventana en el monitor
   indicado durante los ocho segundos de espera. Usar ambos modos,
   alternando AB/BA en cinco pares por salida, 10 s por repetición y pausas
   equivalentes. Comprobar salida 0 antes de analizar. Conservar archivo
   por salida, repetición y modo; el alias `OBJETIVO` interno no identifica
   físicamente el monitor.
3. Guardar tasas por segundo, distribución de envíos y presentaciones
   p50/p95/p99, porcentaje descartado sobre el total atribuible, fracción
   no atribuible, pico de feedbacks pendientes y latencia de envío→pantalla.
   Comparar medianas e intervalos entre pares como unidades experimentales,
   no tratar fotogramas de una misma prueba como réplicas independientes.
   Controlar retardo end-to-end adicional de muestreo y no llamar a esta
   medición entrada-a-fotones ni recuento exacto de vblanks.
4. Muestrear al inicio/fin contadores CPU de `kwin_wayland` y del capturador
   con `/proc/PID/stat` (utime+stime y starttime; leer ticks por segundo con
   `getconf CLK_TCK`), y PSI CPU/E/S/memoria con `/proc/pressure/{cpu,io,memory}`.
   Si están disponibles, muestrear 1 Hz los `drm-engine-*` de
   `/proc/PID/fdinfo/*`, deduplicando por dispositivo y cliente, y
   etiquetar valores ausentes/lecturas denegadas. Para KWin usar PID y
   starttime estables; descartar una repetición con reinicio o modo cambiado.
   Dejar CPU y GPU sin perf/ftrace/sudo durante la medición. Repetir al menos
   un par sin muestreador para estimar su coste. Las métricas globales no
   permiten atribuir consumos a una salida individual sin este contraste.
   Fuentes: [DRM client usage](https://docs.kernel.org/gpu/drm-usage-stats.html),
   [PSI](https://docs.kernel.org/accounting/psi.html),
   [proc](https://docs.kernel.org/filesystems/proc.html).
5. Separar totalmente este ensayo del futuro estudio con carga ajena. No
   introducir trabajo concurrente sintético mientras existan servicios
   operativos en una ventana crítica; la comparación en reposo determina
   primero si merece la pena.

Ejemplo por repetición, desde la sesión autorizada:

```sh
umask 077
nombre=$(mktemp)
"$CAPTURA_DIR/capturar-presentacion" --salida eDP-1 --segundos 10 --espera 8 --ritmo feedback >"$nombre" &&
python3 -B /ruta/a/presentacion.py "$nombre"
```

Treinta repeticiones son 5 minutos de tiempo medido más esperas y pausas.
A 165 Hz, el orden esperado es hasta ~1650 filas por ensayo de 10 s sin
duplicar feedback. Con dos pantallas de 60 Hz y una de 165 Hz, decenas
de miles de filas (~28 500 a la frecuencia nominal para 30 ensayos).
Las filas suelen ocupar cientos de bytes; prever 10 MiB de trabajo local
más margen para muestreo e informes, sin contar muestras extraordinarias
ni duplicados. Límite del cliente: 20 000 filas por ensayo, 15 s, dos
búferes de 320×180×4 bytes (450 KiB en total), sin capturas. Publicar
agregados, no trazas de entornos reales, previa revisión de privacidad.

## Verificación sin escritorio

Compilar siguiendo CAPTURA-WAYLAND.md. Además del test previo:

```sh
python3 -B test_ritmo.py "$CAPTURA_DIR" /ruta/a/presentacion.py
```

El compositor sintético privado entrega callbacks oportunos pero demora
feedbacks, con un descarte resuelto fuera de orden. La prueba exige que
el modo por feedback no tenga más de un resultado pendiente, que el modo
por frame supere uno sin rebasar tres y que aumente el envío en ese escenario
deliberadamente artificial. Son resultados de protocolo, no una medición
de KDE ni una recomendación de cambiar parámetros del sistema.
