# Slimbook: ventana comparativa y reutilización PG-002

## Comparación Liquorix / Ubuntu Generic (no autorizada todavía)

Se comprobaron en solo lectura el kernel activo 7.3.6-1-liquorix-amd64 y los
dos pares vmlinuz/initramfs instalados. Ambos aparecen por su nombre en el
submenú «Advanced options for Ubuntu» de GRUB. La lectura actual de Secure
Boot es «disabled»; se registra como línea base, no se propone cambiarlo.
El arranque existente reporta firmware 8,492 s, cargador 33,420 s, kernel
3,694 s y usuarios 16,024 s. La demora del cargador no está atribuida a
recordfail y no debe mezclarse con los tiempos del ensayo de kernels.

| Minutos | Actuación | Condición de continuación |
|---|---|---|
| 0–5 | Con Carlos presente físicamente, confirmar dos reinicios, CA estable, ventana sin migración/recuperación, trabajos de disco, runners activos y sesiones remotas imprescindibles. Comparar alcance, temporizadores, pausa científica, panel apagado y servicios esperados. | Si quedan operaciones legítimas, aplazar. Verificar contacto local, teclado y menú GRUB, entrada anterior y vía de recuperación disponible. No guardar datos privados en resultados. |
| 5–12 | Liquorix: capturar versión/config efectiva, cpufreq/CPPC y boost, memoria/PSI, temperatura, 3 pruebas breves C 1T/2T y latencia, red y gráfico de referencia. | Configuración y herramientas iguales para los dos bloques; mismos periféricos, escena, alimentación y margen térmico. |
| 12–17 | Primer reinicio autorizado; elegir manualmente Ubuntu genérico **7.0.0-48**, no recovery; confirmar desde la sesión `uname -r` y comprobar servicios y montaje. | No cambiar GRUB ni el predeterminado. Si faltan piezas críticas, cancelar el bloque y retornar sin intentar reparar en la ventana. |
| 17–27 | Repetir puntos de medición; verificar monitorización, red, NVMe, KDE/Wayland, GPU y controles de seguridad. | AB solo indica diferencia entre sistemas completos. Si falta métrica, marcar ausencia. |
| 27–33 | Segundo reinicio autorizado, elegir explícitamente Liquorix y comprobar versión. | Si falla arranque, usar la entrada de recuperación que Carlos haya confirmado y escalar; no cambiar políticas de arranque. |
| 33–40 | Verificar continuidad (sesión local, montajes, agentes, runner, progreso y próximo vencimiento del gestor, pausa y panel), conservar registros y cierre. | Si el ensayo se retrasa, reservar siempre el tiempo del retorno; no abrir una nueva carga para completar la tabla. |

Durante los bloques se medirán p50/p95 de latencia de planificación y
presentación solo si hay fixture comparable, duración/caudal 1T y 2T,
frecuencias efectivas APERF/MPERF en la misma ventana temporal si son
accesibles, ciclos/instrucciones/IPC **del mismo grupo medido**, fallos de
caché, migraciones y contexto. Registrar muestras de residencia/temperatura,
PSI CPU/memoria/E/S, frecuencia solicitada y perfil aparte. No interpretar
un contador incompatible como cero ni el boost anunciado como frecuencia
efectiva. No improvisar un ensayo de 16 hilos si el presupuesto operativo
solo admite dos. No iniciar cargas productivas para simular los servicios.

Comprobar mitigaciones en sysfs, auditoría efectiva y opción de compilación,
estado de Secure Boot, permisos de contadores, estado de servicios, rutas y
frecuencias de pantallas, VA-API real en la reproducción de referencia y
controlador gráfico efectivo. El kernel candidato no se instala ni se deja
predeterminado. Verificar el retorno antes de decidir nada. No comparar
un gestor con ejecuciones antiguas y pausadas como si se hubiesen reactivado.

**Wayland B1:** a fecha del ensayo, #11, #14, #16, #17 seguían abiertas.
Verificar integración auditada en el orden #11→#16 y #14→#17 y composición
probada. Después proponer 15–20 min con Carlos solo para colocar la superficie
y validar pantalla: cinco pares AB/BA de 10 s por 165/60/60 Hz con misma
escena y sin modificar efectos, VRR, escalado o refresco. Usar ambos modos,
identificar descartes/salidas ambiguas y reportar CPU/RSS/KWin y GPU si son
observables. Latencia envío-presentación no equivale a entrada-fotón.

## PG-002: alcance del conocimiento y reutilización

| Capa | Reutilizar | Comprobar antes de aplicar |
|---|---|---|
| Linux general | principios de control, cgroups v2, PSI y metodología de verificación/reversión | no inferir que un controlador efectivo existe por su nombre; detectar jerarquía, delegación y disponibilidad |
| Distribución | comprobación de paquetes, firmware, permisos y unidad de recuperación | rutas y nombres de Ubuntu no universales; no instalar ni elevar globalmente de forma implícita |
| Kernel | matriz de opciones, contadores y prueba de retorno de #8/#9 | detectar versión, compilación, boot efectivo y políticas; nunca elegir Liquorix por etiqueta de rendimiento |
| Microarquitectura | bancos #12/#15, matriz caché/coherencia, acceso dependiente y saltos | inferir topología sysfs y CPUID, no trasladar tamaños o afinidades del 5700U |
| Hardware | lector pasivo NVMe/red y sensores de #10/#13 | identificar controlador, firmware y permisos; no imponer APST=0 a otra controladora o AP distinto |
| Entorno gráfico | capturador #14/#17 y analizador #11/#16 | comprobar disponibilidad wp_presentation, relojes y atribución; no asumir KWin, VRR o 165 Hz |
| Equipo | versiones y límites del Slimbook, dos gestores CPU sin conflicto observado, APST=0 | son decisiones de conservación locales, no reglas globales ni inferencias para batería |
| Instrumentos y procedimientos | hashes, observación de bajo impacto, captura, bancos acotados, informe de ausencia y restauración | elegir solo instrumentos aplicables, medir su coste y preservar observaciones negativas |

Cada regla futura indicará identificador, autoridad, requisitos, exclusiones,
evidencia y nivel, comprobación y riesgo, validación y reversión. Un equipo
nuevo se inventaría primero, se muestra un plan aplicable y se esperan solo
las autorizaciones críticas, luego se valida y documenta. No se propone aún
reorganizar el repositorio ni se implementa un motor de aprovisionamiento.
Conservar ambos gestores de CPU, APST=0 y no reabrir el ancho Wi‑Fi de 20 MHz
salvo síntoma o evidencia nueva. La prueba de caudal requiere un par autorizado.
