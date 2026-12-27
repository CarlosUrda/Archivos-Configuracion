# Diagnóstico de una captura inválida (OE-B1-DIAG-01)

Las capturas rechazadas conservan el código 2. El diagnóstico se emite una sola vez en stderr, antes de limpiar la sesión, con el prefijo versionado `diagnostico=1`. Contiene fase, primera causa, máscara objetivo y actual, filas, pendientes, pico y, cuando el reloj es válido, tiempo transcurrido en la fase al primer fallo. Las máscaras son alias binarios locales de esa sesión, no números de monitores físicos, nombres de conectores o EDID. La primera causa no cambia si se observa un fallo posterior. Los callbacks terminales, incluido el cierre de la ventana, registran la causa y fase al ser despachados. El orden entre esos callbacks es el observado por el cliente, incluso si llegan en el mismo lote; no equivale a una cronología global. Las señales asíncronas se constatan al consultar su indicador y los fallos de transporte cuando la operación o el bucle los detectan. Si no se conoce su orden real respecto de otros eventos, el diagnóstico conserva la primera causa registrada y no impone una precedencia temporal retrospectiva. Los datos no se registran por fotograma. Un error durante la escritura de stdout puede dejar bytes parciales: no consumir stdout de ningún proceso con código distinto de cero. El contrato JSONL exitoso y las guardas no cambian.

## Reproducción privada

Con el conjunto de dependencias Wayland ya verificado, ejecutar `sh compilar.sh RAIZ_PRIVADA_EXTRAIDA`; sobre el directorio resultante ejecutar `python3 -B test_diagnostico.py DIRECTORIO`. El banco crea su propio socket y no recibe variables de sesión de escritorio. Los scripts previos test_captura.py y test_ritmo.py continúan verificando trazas y composición con el analizador; no sustituir por captura B1.

## Propuesta para una futura ventana, no autorizada

Una sola captura exploratoria, en la pantalla integrada, sin iniciar los restantes brazos. Comunicar al operador el alias visible LCD y mostrar una tarjeta de la prueba con ese alias antes del inicio, sin añadir reglas de KWin ni forzar foco o posición. El operador confirma explícitamente dónde está la ventana; si no confirma a tiempo o la máscara no es exclusivamente la esperada, no continuar. Mantener los 8 s como hipótesis por comprobar, no ampliar la espera por rutina. Una confirmación humana no sustituye la comprobación del capturador. Un cliente Wayland normal no puede garantizar posiciones globales arbitrarias. La disponibilidad de alias visible y un mecanismo de confirmación acotado se comprobarán antes de solicitar la ventana; no forman parte del contrato JSONL ni se reclaman ya implantados.

## Modalidad real explícita: preparación pendiente, B1 cerrada

El banco sintético conserva su conector PRUEBA-1 y su socket privado
prueba-wayland. La opción LCD real se selecciona de forma explícita, sólo para
eDP-1, un segundo, ocho segundos de puerta, ritmo feedback y un descriptor
de acuse local. El capturador rechaza WAYLAND_SOCKET, un nombre de socket
no local, un directorio de sesión no privado, un UID ajeno, y cualquier modo
real distinto. Con descriptor y sin modalidad real sólo se admite el banco
privado con PRUEBA-1 y puerta de ocho segundos. Sin descriptor y sin modalidad
real sólo se admiten comandos legados sobre el socket privado prueba-wayland,
con PRUEBA-1 y una espera de 1 a 30 segundos, usando la colocación y diagnóstico
de #22. PRUEBA-2 se admite únicamente como negativo sin salida. Ninguna de las
dos rutas de banco acredita una medición en KWin.

Después de auditoría y autorización separada, el operador usaría el lanzador
confirmar_lcd.py en un terminal interactivo, con la ruta del binario exacto.
El texto del terminal se muestra antes de iniciar. Tras recibir LCD_LISTA,
escribir exactamente LCD y pulsar Intro sólo si la ventana «Prueba de
latencia — LCD eDP-1» está enteramente en dicho panel. No confirmar si se
ve distribuida, en otro monitor o no se ve. No ampliar el plazo: EOF, texto
inválido, cancelación o timeout no producen acuse. Ante discontinuidad,
modo no válido, ausencia de acuse o cualquier retorno no cero, detener,
conservar la causa y no consumir JSONL ni reintentar. No usar hipótesis de
frecuencia fija sin evidencia separada.

El lanzador conserva stdout y stderr en un directorio privado de la sesión
(0700; archivos 0600). Es temporal y debe custodiarse antes de cerrar sesión
si existe autorización para conservar la evidencia. No captura pantalla ni
entrada ajena a la confirmación. Este procedimiento no se ha ejecutado en
Wayland real y no autoriza instalación, cambios de pantalla ni B1.
