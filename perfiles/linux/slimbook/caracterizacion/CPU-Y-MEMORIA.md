# Slimbook, fase 5: microarquitectura y memoria observadas

Solo lecturas pasivas y aperturas de contadores sobre el proceso trivial true. No se provocó contención ni se cambiaron políticas durante la preparación de la migración. No son resultados de una carga de producción.

## Disponibilidad real y límites de la medición

- Zen 2, 8C/16T, dos dominios L3. Los eventos genéricos de ramas, fallos de predicción, L1 de datos, fallos de datos L1 y fallos dTLB/iTLB abrieron y contaron. En el lote de seis eventos los contadores de ramas e iTLB estuvieron multiplexados al 52 % y 47 %. Midiendo parejas agrupadas, ambos llegaron al 100 %. Esto acredita apertura; no comparar cifras del trabajo trivial ni extrapolar su tasa de fallos.
- Eventos específicos publicados por el mapa perf de AMD: se abrieron en parejas l2_cache_req_stat.ic_dc_hit_in_l2 e ic_dc_miss_in_l2, también l1_dtlb_misses y l2_dtlb_misses. Los pares estuvieron al 100 % en la sonda. Sus nombres no convierten una petición de caché en una latencia medida.
- Frontend stalled-cycles soportado en la sonda; backend y LLC-loads/LLC-load-misses genéricos informaron no soportados. El alias L3 ensayado no se pudo abrir por nombre. No sustituir éste por cache-misses y etiquetarlo L3. La presencia de PMU ibs_op/ibs_fetch y msr en sysfs es un indicio de exposición, no una captura. IBS per-thread se rechazó y pide ámbito global; no se inició muestreo global. APERF/MPERF por hilo no admitidos; recurso también falló en ámbito por CPU en la fase anterior. Energía de paquete y de núcleos aparece en powercap pero no es legible por el usuario del ejecutor. No se elevó privilegio. Sin un reloj efectivo o contador energético válido, reportar tiempo de pared y temperatura sin derivar MHz o vatios.
- El mapa L1/L2/TLB y lo que devuelve el contador dependen de la CPU, PMU, versión de perf, modelo y código de evento. Próxima medición: enlazar definición del evento, hardware efectivo, unidad de medida, ámbito y que no esté escalado fuera del umbral; contar instrucciones/ciclos en pareja y dividir solo si ambas muestras válidas comparten ámbito y ejecución. Repetir por pares y misma mitigación, no multiplicar métricas tomadas en condiciones distintas.

## Memoria

MGLRU expone 0x7; THP es madvise, defrag defer+madvise; zswap apagado y no hay zram. Swap local de 2 GiB con 336 KiB usados. Swappiness 60, compactación proactiva 20, overcommit heurístico (0), watermark_scale_factor 10. Los ratios dirty_background/dirty son 10/20; expiración 30 s y temporización de escritura 5 s; son umbrales de gestión, no garantía temporal de persistencia. El kernel mantiene OOM; systemd-oomd estaba inactivo y no existe PSI legible en Liquorix. No se reducen guardas ni se fuerza compactación, presión de memoria o actividad de swap para justificar un ajuste.

Para distinguir uso interactivo, Git/compilación, transferencia y varios agentes, anotar ventanas naturales declaradas por operador sin registrar programas, archivos ni nombres de proyectos por muestra. Informar por separado cuando no exista etiqueta fiable; CPU total y tráfico no identifican una actividad. Repetir deltas de fallos mayores, refault, reclaim directo/kswapd, compactación y swap con los mismos intervalos. Añadir a futuro PSI de grupo si disponible, contadores memory.events por scope y resultados de latencia comparables. Los intervalos pasivos de esta entrega no acreditan carga sostenida o eventos raros.

## Ensayo controlado posterior

SMT: fijar dos procesos sintéticos sin permisos elevados en (a) hilos hermanos, (b) núcleos distintos con L3 común y (c) dominios L3 separados, usando los siblings reales de sysfs. Comparar mismo trabajo y datos privados de prueba, sin migrar procesos reales ni desactivar SMT. Para cachés/TLB usar conjunto fijo reproducible por tamaño, primero caché caliente y por separado primera lectura, sin vaciar cachés del sistema. Orden cruzado, temperatura inicial comparable, repeticiones y lectura de p95/p99 del proceso interactivo. Si una diferencia no se reproduce, se conserva configuración. No trasladar el ensayo a la ventana de MIG-007.

Fuentes: [seguridad de perf](https://docs.kernel.org/admin-guide/perf-security.html), [AMD IBS en Linux](https://docs.kernel.org/arch/x86/amd-ibs.html), [MGLRU](https://docs.kernel.org/admin-guide/mm/multigen_lru.html), [THP](https://docs.kernel.org/admin-guide/mm/transhuge.html), [VM sysctl](https://docs.kernel.org/admin-guide/sysctl/vm.html).

### Muestra Fase 5 de bajo impacto

Tres intervalos contiguos de 10 s de actividad ordinaria sin etiqueta de compilación o transferencia: 2,74–5,37 % de CPU media, 20,45–20,46 GiB disponibles y ningún delta de swap, fallos mayores, reclaim directo, compactación u OOM en ese tramo. La sonda reutilizada consumió 25,85 ms de CPU durante 30,026 s y 13 492 KiB de RSS máximo. Se contaron 2694 segmentos TCP de salida, sin retransmisiones durante la muestra; no indica capacidad de enlace. Conclusión limitada: no hay un motivo medido aquí para activar zswap/ZRAM o tocar colas/IRQ. Esta observación no sustituye muestras durante carga manifiesta.
