# Slimbook, fase 11: cierre técnico y siguiente equipo

Cierre de investigación, no de las autorizaciones pendientes. No se modificaron montajes, perfiles, firmware, kernel, servicios, aplicaciones o ajustes del anfitrión; no se inició el Lenovo. La comparación de kernels y la medición gráfica real **no se han ejecutado**.

## Criterios de decisión

| Estado | Elemento y evidencia | Requisito para reconsiderar / reversión |
|---|---|---|
| **Conservar** | Kernel Liquorix operativo y entrada Ubuntu genérica ya instalada; ninguno se adopta por etiqueta. AMD P-State desactivado desde línea compilada Liquorix; CPPC anunciado, `bios_limit=1,8 GHz` coincide con estado superior de ACPI. Boost dinámico, no permanentemente apagado. | Ventana autorizada antes de seleccionar Ubuntu, comparación de sistema completo y retorno a Liquorix. No forzar _PPC/boost ni alterar mitigaciones. |
| **Conservar** | Auto-cpufreq es el único escritor continuo observado. cpufrequtils configura performance en arranque; no se observa conflicto continuo. PPD inactivo. PowerDevil no es un escritor directo de escalado por su acción de perfiles. | Sólo reconsiderar redundancia tras acreditar un conflicto de estado o necesidad de sustitución; gobernar cada dominio con una sola autoridad continua. No modificar servicios al cierre. |
| **Conservar** | NVMe ext4: políticas anteriores intactas (none, WBT, APST=0 de GRUB). La nueva referencia Git no presenta incidencia reproducible. WAL/FULL previo correcto. | No alterar APST, colas, writeback o durabilidad por intuición. Si hay un problema atribuido y ventana, aislar una variable, probar recuperación y revertir al valor original ante errores, degradación o inestabilidad. |
| **Conservar** | Wi-Fi AX200 asociado a 20 MHz, coherente con el anuncio del AP acreditado en fase 8; no se ha determinado por qué el AP opera así. Power save según default de NetworkManager. BBR3 activo por default del kernel, noqueue de interfaz. | No reabrir el ancho ni consultar router. Falta par de pruebas autorizado de red; sin saturación, offloads o pérdida inducida, no forzar buffers o afinidad. |
| **Conservar** | Pantallas 165/60/60 Hz y KDE/Wayland intactos; aceleración de vídeo comprobada previamente en el caso Brave. | Ninguna recomendación de eliminar desenfoque, XWayland o cambiar frecuencia sin B1 y señal reproducible. |
| **Descartar como acción actual** | SMT desactivado, afinidad fija, aislamiento de CPU, forcing de IRQ, tuning masivo, privilegios adicionales de perf, cambios de seguridad, ensayos en batería, reconversión o actualización de kernel. | No aplicarlos. No confundir mejora de una microprueba con criterio para cambiar producción. |
| **Candidata de software PG-002** | Reducir resultados privados al final, acumular por lotes, favorecer localidad y separar escrituras independientes, con check de semántica. #19 y #20 demuestran un banco pequeño, no mejora del sistema general. | Aplicar primero a contadores no autoritativos, con datos sintéticos, equivalencia funcional, rango, límites de memoria y comparación frente a serial. Descartar si altera visibilidad, exactitud o persistencia del contrato. Reversión: versión previa del código, no reversión del host. |
| **Pendiente** | Latencia real de arranque (33,42 s de cargador; no atribuida), kernel A/B, Wayland B1 y rendimiento real bajo carga controlada. | No presentar como mejoras aplicadas ni pendientes técnicos como autorizaciones implícitas. No duplicar auditorías. |

### Contraste adicional de almacenamiento

El 09-12-2026 a las 00:54 UTC, sin presión observada ni cargas de almacenamiento sensibles detectadas en la verificación previa, se creó un repositorio efímero dentro de un directorio dedicado ext4/NVMe. 192 archivos sintéticos de 512 B (96 KiB de datos de fixture, no medida de escritura física), Git 2.53.0, cinco repeticiones por modo en una tanda de menos de un segundo. No se leyó, abrió ni modificó ningún repositorio, dispositivo de datos ni base operativa en este banco. El índice y el commit efímeros sólo pertenecían a ese temporal y se retiraron con él.

| Operación | Mediana | Comprobación |
|---|---:|---|
| git status limpio | 4,060 ms | 5/5 resultados vacíos |
| git status con un cambio de 1 byte y mismo tamaño | 4,231 ms | 5/5 detectaron exactamente el mismo fichero |
| Enumerar, abrir y calcular SHA-256 de los 192 archivos | 4,001 ms | 5/5 huella del fixture exacta |

Resultado válido para metadatos/archivos pequeños con caché caliente; incluye arranque de Git en los dos primeros casos, no mide velocidad sostenida, SSD crudo, cola profunda, fsync, gran repositorio o contención. Se reutiliza WAL/FULL de fase 1 (960 commits, p95 por tanda 1,593–1,677 ms, 15/15 integridad) sin repetir escrituras. No se comparan las dos pruebas como si midieran la misma operación. No se generó tráfico de prueba ni se reabrió el ancho Wi-Fi.

```sh
python3 -B prueba-git-sintetico.py
timeout 15s python3 -B medir-git-sintetico.py --scratch /directorio/dedicado/pruebas > muestras.local.json
```

El control requiere ext4 en NVMe, rw, margen libre de 256 MiB y directorio preexistente. No usar ubicaciones operativas. Git no carga configuración global ni hooks; el proceso no usa red. Los resultados y manifiesto excluyen rutas personales y datos operativos.

### Ventana de comparación de kernel, 30–40 minutos, dos reinicios

No se ha autorizado ni iniciado. Checkpoint de referencia: [procedimiento técnico de #19](https://github.com/CarlosUrda/Archivos-Configuracion/pull/19). Acordar presencia local con Carlos y margen explícito para retornar al kernel anterior.

1. **0–5 min:** comprobar ausencia de MIG, trabajos sensibles/runners, ventana de temporizadores, CA, teclado, acceso local y entradas de recuperación. Si no está todo preparado, aplazar.
2. **5–12 min:** referencia Liquorix. Medir misma carga sintética corta 1T/2T y latencias cuando el instrumento sea comparable; comprobar perfiles, protección, mitigaciones, controladores, gráfica y servicios.
3. **12–17 min:** primer reinicio independiente autorizado; selección manual de Ubuntu 7.0.0-48-generic existente. Sin persistir cambios en GRUB. Verificar versión, pantallas, montajes, red, servicios y seguridad antes de lanzar pruebas.
4. **17–27 min:** repetir sólo las cargas compatibles con mismas pantallas, temperatura y CA. Si falta métrica, declararla no disponible. Criterio propuesto de adopción: mejora repetible en carga útil o p95 sin regresión relevante de latencia, seguridad, estabilidad, integridad o funcionamiento de periféricos. Una única comparación no basta para una adopción permanente.
5. **27–33 min:** segundo reinicio autorizado; selección manual de Liquorix, cotejar versión y servicios. Ante fallo, abandonar benchmark y retornar sin intentar cambios de configuración en la ventana. Si se agota el tiempo, priorizar retorno.
6. **33–40 min:** validar continuidad de escritorio, montajes, red y agentes con evidencias, documentar incidencias, cerrar. No activar ni reanudar automáticamente proyectos, servicios que estaban apagados o tareas pausadas.

### Wayland B1 y el siguiente equipo

El cotejo independiente del estado de #11, #14, #16, #17 los encontró abiertos, no borrador y sin decisión de revisión en el campo consultado. El capturador y analizador tienen evidencia sintética previa; eso no sustituye integración auditada ni resultados por pantalla. Mantener como dependencias #11→#16 y #14→#17 y la combinación del capturador/analizador aprobada. No se vuelve a solicitar auditoría en las PR anteriores, no se mide el escritorio real y no se presume cita B1. Un ensayo futuro exige autorización de interacción local, tres pantallas diferenciadas y controles de ritmo, descarte, CPU y salida ambigua.

**Lenovo queda registrado como siguiente equipo, sin acceso ni actuación en esta fase.** Inicio futuro: inventario pasivo específico de versiones, topología, perfiles, almacenamiento, radio y salida gráfica; contraste de dependencias y permisos. Reutilizar metodología y sondas que el equipo admita, no extrapolar arquitectura Zen 2, afinidades, flags de energía, controladores, frecuencias de pantallas ni parámetros de GRUB del Slimbook. Preservar un baseline y fijar criterios/características antes/después sólo tras encargo independiente.
