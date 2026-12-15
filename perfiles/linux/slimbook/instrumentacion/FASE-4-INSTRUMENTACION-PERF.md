# Slimbook, fase 4: contadores disponibles y receta comparativa

Inventario de solo lectura y microsonda `true` ejecutados en el Slimbook con Liquorix y perf 7.3.6-lqx1, sin reinicio, sudo, cambios de permisos ni carga sostenida. El kernel Ubuntu se comparó por configuración instalada, **no se arrancó**.

## Qué se pudo medir desde el ejecutor

| Evento y ámbito | Resultado real | Interpretación |
| --- | --- | --- |
| `cycles:u,instructions:u,cache-references:u,cache-misses:u` del proceso | Los cuatro cuentan, 100 % de runtime en la sonda. Una muestra: 248743 ciclos, 158774 instrucciones, 13012 referencias y 5164 fallos. | Disponibilidad, no resultado de rendimiento. Los eventos genéricos de caché no deben describirse como LLC/L1 específicos sin verificar el mapa de eventos Zen 2. |
| `task-clock:u,context-switches:u,cpu-migrations:u` del proceso | Los tres cuentan: 1,13 ms, 0 y 0 en una muestra. | Cero se diferencia de no contado/no soportado. Con sufijo usuario no se acredita observabilidad integral del planificador; validar si la sonda mide el patrón esperado antes de interpretarlo. |
| `context-switches:k,cpu-migrations:k` | No disponibles: rechazo de política, rc=1, `perf_event_paranoid=2`. | No bajar la política ni pedir privilegios para este ensayo. |
| `msr/aperf/`, `msr/mperf/`, `msr/tsc/` | Alias PMU presentes, CPU anuncia aperfmperf, pero cada apertura por hilo dio «Invalid event […] in per-thread mode»; en ámbito `-a -C 0` con `true`, cada una dio EINVAL (rc=1). `/dev/cpu/0/msr` no visible. | No afirmar falta de soporte del silicio ni atribuir EINVAL a una causa única. No se pudo obtener reloj entregado mediante APERF/MPERF. Comparar throughput y p95/p99 sin hacer pasar ciclos/task-clock por APERF/MPERF. |

La prueba real agrupó solicitudes en una llamada por lote, no usó un grupo perf atómico; en el arranque alternativo puede cambiar el multiplexado. PMC genéricos de cache/ciclos pueden tener restricciones de programación o ruido de otras tareas. No comparar valores de la sonda `true`.

## Kernel activo frente a candidato instalado

| Aspecto | Liquorix 7.3.6-1 (arrancado) | Ubuntu 7.0.0-48-generic (solo config de instalación) |
| --- | --- | --- |
| Familia de planificación | `SCHED_ALT=y`, `SCHED_PDS=y`, `ZEN_INTERACTIVE=y`; usar PDS en la hipótesis | No se observan símbolos SCHED_ALT/SCHED_PDS en la config. Familia upstream para clases normales, con `SCHED_CLASS_EXT=y`, no prueba que exista un planificador BPF cargado |
| Preemption | `PREEMPT=y`, `PREEMPT_DYNAMIC=n` | `PREEMPT_LAZY=y`, `PREEMPT_DYNAMIC=y`; medir modo efectivo tras arrancar |
| Tick | `HZ=1000`, `NO_HZ_FULL=y` | Mismas opciones compiladas, sin concluir que los mismos CPU están en full dynticks |
| PSI | `PSI=y`, por defecto desactivado; /proc/pressure no disponible en la muestra | `PSI=y`, el default no lo desactiva; verificar interfaces y deltas |
| Frecuencia CPU | AMD P-State compilado, desactivado por la línea integrada, acpi-cpufreq activo | AMD P-State compilado, sin la desactivación integrada Liquorix; no sabemos driver/modo efectivo |
| contadores | PERF_EVENTS=y, X86_MSR=m; disponibilidad arriba | PERF_EVENTS=y, X86_MSR=m, disponibilidad **sin comprobar** |

Comparar kernels completos no identifica por sí solo si un efecto se debe a PDS, ahorro de energía, compilación, EPP, preemption, diferencias de versión u otros componentes. No se asignará causa a PDS sin controlar alternativas. El protocolo de fase 3 controla arranque/reversión. Ningún ajuste de `audit`, `split_lock_detect`, perfil de CPU o seguridad se propone degradar.

## Comprobaciones y receta (sin arrancar B ni lanzar carga)

- `LC_ALL=C python3 -B sonda-perf.py` consulta configuraciones filtradas y disponibilidad real. `--msr-system-wide` añade tres aperturas breves sólo sobre un CPU con `true`; no perfila nombres de procesos ni retiene trazas. Enlace del PMU no equivale a apertura; la sonda imprime estados y códigos separados. Salida JSON local: no subir sin revisión de privacidad.
- `python3 -B prueba-sonda-perf.py` comprueba parser/privacidad (4/4). No llama a perf. La prueba nativa que valida disponibilidad es separada.
- **A/B futuro únicamente en ventana aprobada y con reversión.** Reusar la misma prueba sintética corta de Fase 1 en ambos kernels, mismo NVMe local, alimentación externa, temperatura de partida, servicios, topología/CPUs y perfil. Fijar repositorio o generador exacto, tamaño del input y versión de herramienta, semilla, duraciones y timers. No tocar SQLite operativo, no modificar governor/cgroups o throttling para forzar frecuencia, no usar credenciales, no competir con la migración. Medir carga de pared, tiempo CPU/IPC, p95/p99 de despertares, estadísticas de cache y cambios de contexto por trabajo completado, y resultado correcto. No mezclar warmup ni ventanas térmicas distintas. Si la carga consume varios procesos, confirmar el alcance de herencia de perf y dejar constancia de si hay suma por árbol.
- **Protocolo de contadores:** `LC_ALL=C perf stat --no-big-num -x ';' -e cycles:u,instructions:u,cache-references:u,cache-misses:u -- COMANDO_SINTÉTICO` y, si conviene, un lote separado con `task-clock:u,context-switches:u,cpu-migrations:u`. Sólo ratios con eventos válidos, el mismo ámbito y un porcentaje de ejecución fiable (preferir >95 % y control de degradación), valorando agrupación de eventos si cabe en el PMU. Sin eventos IRQ/ftrace validados, no inferir latencia del scheduler de un conteo. Medir frecuencia efectiva sólo con contadores entregados válidos (y una referencia frecuencia/tiempo apropiada), no con `scaling_cur_freq` o división de ciclos sin cotejar dominios.
- **Criterio:** registrar al menos tres repeticiones por condición, controles de integridad, límites y resultados negativos; alternar orden cuando el calendario lo permita y no comparar pares ambientalmente discordantes. Usar mediana y dispersión, diferencias consistentes bajo igual trabajo y ventanas, con p95/p99 si se recogen muestras suficientes. Si un contador es inaccesible en un kernel, acotar la comparación al ámbito común sin bajar guardas.

Fuentes: [seguridad de perf](https://docs.kernel.org/admin-guide/perf-security.html), manual local `perf-stat` para columnas y semántica, [sched_ext](https://docs.kernel.org/scheduler/sched-ext.html), [PSI](https://docs.kernel.org/accounting/psi.html), [Liquorix/PDS](https://liquorix.net/).

## Comprobaciones adicionales de configuración

| Aspecto | Liquorix | Ubuntu Generic instalado | Qué medir |
|---|---|---|---|
| RCU | PREEMPT_RCU, RCU_NOCB_CPU y DEFAULT_ALL compilados | PREEMPT_RCU y RCU_NOCB_CPU sin DEFAULT_ALL | Diferencia prevista en colocación de hilos y trabajo diferido; no atribuir activación efectiva ni coste sin medir. |
| Workqueues | WQ_POWER_EFFICIENT_DEFAULT, parámetro efectivo Y observado; sin WQ_CPU_INTENSIVE_REPORT | Mismo default compilado, WQ_CPU_INTENSIVE_REPORT compilado; ejecución no observada | Distinguir política por defecto, configuración de cada cola y carga realmente ejecutada. |
| Auditoría | AUDIT y AUDITSYSCALL compilados; arranque con audit=0 de Liquorix | Ambos compilados, sin esa línea integrada | Comparar estado efectivo sin reducir seguridad ni usarlo como prueba de velocidad. |
| CPU y compilación | AMD P-State default 3 compilado, opción de arranque lo deshabilita | Mismo default compilado, no se ha verificado el modo arrancado | Mirar driver, EPP y límites; no afirmar optimización específica Zen 2 por nombre del paquete. |

La sonda transversal de esta entrega permite contrastar memoria, NVMe, red, cgroups y exposición de PSI junto con el protocolo de KDE. Véase [diagnóstico de subsistemas](SUBSISTEMAS-Y-RESPUESTA.md).
