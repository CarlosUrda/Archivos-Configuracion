# Slimbook, fase 9: qué efectos de localidad se reproducen

## Medición acotada

Liquorix 7.3.6-1, Ryzen 7 5700U, alimentación externa. 12 parejas, 4 por clase,
5 repeticiones por pareja y variante, 180 observaciones. Una pareja concurrente
por ensayo; orden seudoaleatorio fijo y sentido invertido en repeticiones
alternas. Total 2,32 s de pared, 50,625 °C al inicio y máximo muestreado. La prueba
no cambia afinidades fuera de sus propios procesos. Se reutilizó sin modificar
la microcarga de la PR #15, revisión
`440ca820f86a9387a655bf06315bb3932b00f6fd`,
SHA-256 del C `8427a50803ae546fb48fdf458b464e78d1b5dfeaa5d9b3e03def7e22df0838de`;
binario local `c908185c5529dce14610e885824b7df9901fb46965bb3010138d4b4a0b5a5c95`.
Contexto de caché, localidad y saltos de las PR #12 y #18; no se repitieron sus
pruebas escalares. No se midieron IPC, GHz, caudal de producción ni energía en
esta tanda.

| Par | Token | Línea compartida | Líneas separadas |
|---|---:|---:|---:|
| Hermandad SMT | 886,06 | 15,32 | 8,13 |
| Núcleos distintos, mismo L3 | 903,66 | 24,07 | 8,66 |
| Núcleos distintos, L3 diferentes | 998,02 | 22,78 | 8,93 |

Valores en ns/operación, mediana de las cuatro medianas de pareja. «Token»
incluye espera, sincronización y planificación: no es una medida de latencia
física de una línea. Las cuatro medianas entre dominios (979,52–1013,56) superan
las cuatro dentro del mismo L3 (644,60–908,20). Diferencia agregada +10,4%;
la tanda anterior dio aproximadamente +22% con una pareja y en otras
condiciones. La dirección del efecto se reproduce; el porcentaje no es una
constante. Separar las líneas de contadores redujo la mediana un 47–64% en
estas microcargas, no en aplicaciones reales. SMT no sale universalmente peor:
dos hilos comparten núcleo y su interacción cambia con el grado de comunicación.
El hecho de que los contadores compartidos entre L3 no sean siempre los más
lentos impide extraer una regla única de afinidad.

**Decisión:** conservar el planificador y las afinidades actuales. Priorizar en
C lotes con agregadores privados por trabajador y reducción al final antes que
mover procesos de producción. En Python comparar procesos independientes y
transferencias por lotes frente a una cola por elemento; los objetos, el GIL,
la serialización y el tamaño de los lotes pueden dominar el efecto. Evitar
atribuir al núcleo diferencias entre procesos que escriben el mismo archivo.

## Próxima validación representativa

| Carga | Pareja A/B con trabajo idéntico | Resultado y control |
|---|---|---|
| C, agregación por clave | contadores por elemento frente a contadores por hilo alineados y reducción | checksum de salida, elementos/s, IPC y fallos si se habilitan; 256 KiB, 4 MiB y 8 MiB totales; mismos tipos, elementos y operaciones semánticas |
| Python, dos procesos | resultados pequeños enviados uno a uno frente a reducción por lotes | p50/p95 y elementos/s; separar inicio de intérprete, serialización y cálculo; mismas entradas y SHA de salida |
| Compilación y actividad interactiva sintética | dos trabajos C sobre un árbol temporal frente a limitación de concurrencia, con muestra ligera de despertadores | compilación/s, p95 de sonda y tiempo total; comparar ambientes y caches equivalentes; no ejecutar jobs de los repositorios |
| Procesamiento de datos | recorrido agrupado por partición frente a disperso, y dos lectores distintos con el mismo conjunto | bytes/s y p95, sin mezclar SQLite o NVMe hasta tener un contraste CPU/memoria; datos generados y orden de entrada fijo |

Empezar con 5 pares AB/BA por condición y, solo si hay hueco y mejora
consistente, repetir en otra ventana. No pinchar servicios o agentes.
Una opción pasa a candidata si conserva resultados, supera ruido entre
réplicas y obtiene ≥5% en rendimiento o ≥10% en p95 sin degradar en >5%
la otra métrica. Estos umbrales son criterios de ensayo, no autorización.
Mantener el límite de dos CPU de trabajo, alerta de temperatura y corte por
carga operativa. Medir coste de la sonda por separado. Sin modificación
permanente, la reversión es finalizar solo los procesos del ensayo; preservar
los datos y la traza de fallos.

## Reproducción

Verificar las huellas en `SHA256SUMS`. El JSON conserva las muestras crudas
y la correspondencia lógica de núcleos del Slimbook. Para repetir, recuperar
el C exacto de #15, verificar su huella, compilarlo en un directorio temporal
con `cc -O2 -Wall -Wextra -Werror -pthread coherencia.c -o coherencia` y
ejecutar `python3 -I -B medir-coherencia.py ./coherencia`. El arranque del
harness publicado recibe una ruta explícita al binario; el bucle y los datos
son los del ensayo. La selección de esta matriz exige 2 dominios L3 con 4
núcleos y SMT2, y aborta si difiere la topología. No generalizar esa forma a
otro Zen 2. El soporte de `perf` se verifica por evento y kernel: si no se
puede leer, anotar no medido sin reducir protecciones.
