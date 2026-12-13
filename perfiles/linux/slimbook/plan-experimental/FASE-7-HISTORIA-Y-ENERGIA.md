# Slimbook, fase 7: procedencia histórica y observabilidad energética

Confirmación incremental con lecturas acotadas de metadatos, configuración y fuentes autorizadas. Sin cargas, reinicios, cambios de servicios o parámetros, ni lecturas de datos operativos.

## Procedencia

- **APST=0.** El argumento está en la fuente de GRUB y la copia .ucf-dist próxima, ambas con mtime de octubre 2026; también está en GRUB generado y cmdline activa. No está en la copia .prime-backup con mtime enero 2023 ni en la plantilla estándar del paquete grub2-common. Metadata y extensión no autentican autoría, secuencia ni motivo. La búsqueda documental acotada devolvió la constatación de fase 6, no una justificación histórica. El filtro de mensajes NVMe relativos a reset/timeout/APST del arranque actual no tuvo resultados; no prueba ausencia de incidencias históricas ni acerca de SMART.
- **Wi-Fi.** El drop-in que fija wifi.powersave=3 pertenece al paquete network-manager. Confirma la procedencia del fichero, no garantiza que nunca se haya editado. El perfil en uso deja ese parámetro por defecto, coherente con power save ON del interfaz. No se observó evidencia nueva de que el ahorro o el cliente dicten los 20 MHz. Consultar primero ancho anunciado y configuración de un AP administrado, exclusivamente en lectura y con aprobación si corresponde; no se consultó el AP ni se produjo un escaneo.
- **CPU.** cpufrequtils y auto-cpufreq activos, power-profiles-daemon enmascarado. El límite anunciado sigue siendo la entrada de mayor frecuencia de la tabla efectiva, no atribuible a un supuesto recorte _PPC. La justificación histórica de Liquorix para no seleccionar AMD P-State por defecto se documentó en fase 3 y no se extrapola al presente.

## Qué puede medirse

- Alimentación de CA conectada y batería Full / 100 % según el indicador. Ese número es estado de carga, no salud, energía útil ni capacidad real. No provocar prueba en batería.
- Powercap presenta dominios package/core pero los contadores energy_uj tienen modo 0400 y no son legibles por el ejecutor. No cambiar permisos ni inferir energía total de sensores, frecuencia nominal o del nombre del backend. La temperatura y el tiempo para completar la tarea son otras métricas. Si interesa energía de pared, un medidor externo adecuado permitiría comparar bajo la misma alimentación, temperatura ambiente, pantallas y periféricos. APERF/MPERF sigue no disponible en el ámbito acreditado.
- P-states y boost determinan solicitudes de rendimiento; CPPC requiere un controlador que lo utilice; C-states inciden en reposo y latencia de salida. APST gobierna estados internos de la controladora e interactúa con latencia y reposo; PCI Runtime PM y ASPM son mecanismos distintos. No atribuir resultados obtenidos cambiando dos capas a una sola.

## Prioridad de actuación

1. **Cargador y estabilidad:** aplicar cronometraje de Fase 3 en arranques ordinarios futuros autorizados. No cambiar ningún timeout sin distinguir permanencia del menú, firmware y otras fases del cargador.
2. **CPU bajo carga controlada:** A/B de los kernels existentes tras autorización de reinicio/carga. Igual CA, temperatura, periféricos y perfil; primero rendimiento/latencia e integridad en ámbito común de instrumentación. No introducir cambios secundarios de EPP, boost o gobernadores. Sin instrumento fiable, energía queda «no medida».
3. **Red sólo con cuello de botella reproducido:** cotejar ancho del AP por vía autorizada sin cambiar radio, medir latencias y reintentos contra par aprobado. Razonar separadamente sobre power save cliente y ancho/canal; ambas decisiones necesitan ensayos independientes.
4. **APST queda como está:** recuperar origen si aparece evidencia adicional, comprobar capacidades/quirks y definir reversión antes de proponer un ensayo aislado. Requiere autorización específica y pruebas sintéticas ajenas a producción. Distinguir consumo, latencia de primera E/S, temperatura y resets; no aceptar cambios sin confianza en integridad y estabilidad.

Se conservan las guardas y fuentes primarias de fases 3–6. No incluir identificadores de perfiles, SSID, MAC, rutas personales ni registros crudos en la entrega pública.
