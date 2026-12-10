# Diagnóstico de una captura inválida (OE-B1-DIAG-01)

Las capturas rechazadas conservan el código 2. El diagnóstico se emite una sola vez en stderr, antes de limpiar la sesión, con el prefijo versionado `diagnostico=1`. Contiene fase, primera causa, máscara objetivo y actual, filas, pendientes, pico y, cuando el reloj es válido, tiempo transcurrido en la fase al primer fallo. Las máscaras son alias binarios locales de esa sesión, no números de monitores físicos, nombres de conectores o EDID. La primera causa no cambia si se observa un fallo posterior. Los datos no se registran por fotograma. Un error durante la escritura de stdout puede dejar bytes parciales: no consumir stdout de ningún proceso con código distinto de cero. El contrato JSONL exitoso y las guardas no cambian.

## Reproducción privada

Con el conjunto de dependencias Wayland ya verificado, ejecutar `sh compilar.sh RAIZ_PRIVADA_EXTRAIDA`; sobre el directorio resultante ejecutar `python3 -B test_diagnostico.py DIRECTORIO`. El banco crea su propio socket y no recibe variables de sesión de escritorio. Los scripts previos test_captura.py y test_ritmo.py continúan verificando trazas y composición con el analizador; no sustituir por captura B1.

## Propuesta para una futura ventana, no autorizada

Una sola captura exploratoria, en la pantalla integrada, sin iniciar los restantes brazos. Comunicar al operador el alias visible LCD y mostrar una tarjeta de la prueba con ese alias antes del inicio, sin añadir reglas de KWin ni forzar foco o posición. El operador confirma explícitamente dónde está la ventana; si no confirma a tiempo o la máscara no es exclusivamente la esperada, no continuar. Mantener los 8 s como hipótesis por comprobar, no ampliar la espera por rutina. Una confirmación humana no sustituye la comprobación del capturador. Un cliente Wayland normal no puede garantizar posiciones globales arbitrarias. La disponibilidad de alias visible y un mecanismo de confirmación acotado se comprobarán antes de solicitar la ventana; no forman parte del contrato JSONL ni se reclaman ya implantados.
