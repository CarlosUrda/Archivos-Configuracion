# Slimbook, fase 8: primera medición Zen 2 y atribución del ancho Wi-Fi

No se han aplicado configuraciones. Ensayo de CPU deliberadamente corto (0,835 s de pared para 85 observaciones) tras el corte y la primera activación del gestor, sin actividad científica. CA, 41,1→43,8 °C en el sensor, carga de sistema previa 1,00 sobre 16 hilos. Máximo dos procesos de prueba, sin cargas simultáneas ajenas inducidas. No mide frecuencia efectiva, RMS de energía, rendimiento sostenido, comportamiento de un runner ni la sesión KDE.

**Fuentes exactas, todavía pendientes de integración independiente:** PR #12 `edf6062ffd80033c0452dc179a25b34b2804a67a` (micro y topología) y #15 `440ca820f86a9387a655bf06315bb3932b00f6fd` (coherencia C). Se extrajeron los blobs de esos commits. Se comprobaron el salto de patrón y los RMW atómicos en desensamblado. Binarios SHA-256: micro `08ce78c063ae4c40da2a712f9fd7b4b2026ff8cd4a8bd2b8bf276e8ac20bb61d`, coherencia `c908185c5529dce14610e885824b7df9901fb46965bb3010138d4b4a0b5a5c95`. El comando y banderas de cada herramienta figuran en sus PR; medición interna en nanosegundos, cinco ejecuciones por condición, orden directo/inverso alterno, una pareja por clase de afinidad, semilla 42. CPU y temperatura se comprobaron antes y después; no es una muestra estadística de todos los pares físicos. No se usaron contadores globales ni se trasladaron procesos operativos.

| Ensayo | Medianas en ns por paso en este instrumento | Lectura |
|---|---:|---|
| Ramas, 64 KiB, 7 recorridos | agrupado 0,59 / permutado 3,38 | El patrón importa para este programa. No equivale al impacto del predictor en Python o una compilación. |
| Puntero dependiente, 256 KiB | secuencial 1,95 / permutado 3,69 | Conjunto pequeño y localidad favorecen el caso controlado. |
| Puntero dependiente, 8 MiB | secuencial 1,91 / permutado 62,63 | Localidad/prefetch influyen; no convertir la diferencia en una latencia universal de RAM o LLC. |
| Salto por página, 1 MiB | secuencial 4,85 / permutado 10,38 | Cambian traducciones y localidad juntas; no atribuir toda diferencia al TLB. |
| Token por dos hilos, 16 000 rondas | SMT 622,78 / mismo L3 623,64 / L3 distinto 758,91 | Cruce ~22 % más lento que mismo L3 para este bucle. Es ventana de coherencia y espera con pause, no latencia física de una línea. |
| Contadores separados lógicamente | mismo L3: misma línea 9,08 / relleno 6,39; entre L3: 9,57 / 4,32 | Compatible con falso compartimiento. La variante SMT misma línea varió mucho (6,43–59,26): no extrapolar. |

Las dos primeras mejoras candidatas son **probar localidad en buffers propios** y **separar contadores intensivos de un mismo proceso** si una carga real documenta esas rutas. No fijar agentes, SQLite o compilaciones a un dominio L3 basándose en nanosegundos de una microcarga. Próximo contraste: mismos pares AB/BA con más topologías y carga representativa sintética; aceptar solo si reduce p95 o mejora rendimiento reproduciblemente, sin penalizar el otro ni impactos en el escritorio. Reversión: finalizar procesos propios sin dejar afinidades ni configuración.

## Wi-Fi: evidencia del punto de acceso sin disparar escaneo

Consulta pasiva local `iw dev … scan dump`: solo lee caché existente, no lanza escaneo. La entrada identificada como AP asociado se había visto hacía ~2 s: HT anuncia canal primario 36 y **sin canal secundario**; VHT anuncia código 0 (20/40 MHz), segmento 36 y sin segundo segmento. Una lectura de enlace contemporánea en 5180 MHz mostró VHT-MCS 4 RX / 7 TX, dos flujos espaciales y -66 dBm. Junto con las lecturas anteriores de enlace 20 MHz, esta evidencia es compatible con que **el AP anuncie una operación actual de 20 MHz en esa asociación**; no demuestra la configuración permanente del AP, por qué lo elige, el ancho de otros BSS ni ausencia de HE en el hardware. No inferir causalidad del ahorro Wi-Fi. Se conservaron solo los campos anteriores, sin identificador del AP ni red privada.

Para contrastar latencia/caudal, usar un par de laboratorio autorizado en la misma red, con tráfico acotado y separado por dirección: RTT basal, RTT concurrente p95/p99, caudal efectivo, reintentos y verificaciones de estabilidad. Sin el par, no se satura un servicio externo ni se toca el router. APST=0 se conserva; no se reabre su procedencia sin evidencia nueva.

## Desarrollo gráfico y ventana de kernel

Las mediciones reales de 165/60/60 Hz requieren componer y verificar los cambios auditados #11 antes de #16 y #14 antes de #17, y una sesión gráfica que permita colocar la ventana por salida. No hay observaciones nuevas de presentación ni se han cambiado frecuencia, escala, efectos o VRR. Medir feedback y frame por separado; no equiparar tasa de envío con mejora visual. Reservar 15–20 min para captura atendida sin cambios de sistema.

Comparativa Ubuntu/Liquorix: proponer 30–40 min separados de experimentos de GPU y del cierre de MIG. Requiere presencia física, autorizar reinicio de ida y vuelta, confirmar ningún gestor/runner/unidad activa que se interrumpa, preservar reservas, copias, configuraciones y la entrada Liquorix; capturar línea base y disponibilidad de red, pantalla, dispositivos y montaje. Seleccionar Ubuntu manualmente una sola vez (sin cambiar GRUB), verificar seguridad/servicios y volver manualmente a Liquorix. Comprobar arranque, integridad operativa y programación al volver. No hacerlo hasta autorización expresa.
