# Wayland: capturador nativo aislable

Cliente C experimental para la fase de medición gráfica. Utiliza
`xdg-shell`, `wl_shm` y `wp_presentation`. No captura píxeles existentes,
inspecciona otras ventanas, abre entradas físicas, instala paquetes ni cambia
salidas, energía, servicios o preferencias. Abre **su propia ventana visible**
de 320×180; no ejecutarlo durante una ventana operativa crítica.

Importa el analizador Python `presentacion.py` de la fase anterior como
consumidor separado. No incorpora archivos de otros equipos.

## Preparación y compilación reproducibles

En Ubuntu amd64 los tres paquetes de desarrollo se descargan únicamente
mediante los índices autenticados de APT, **sin instalar**. No recurrir a
repositorios no verificados si el paquete fijado no aparece. Verificar los
SHA-256 antes de ejecutar el generador; el fichero de los paquetes y el
de los XML se conservan junto al código. La preparación utilizó Ubuntu
resolute/main, versiones 1.24.0-2 y 1.47-1. El enlace se resuelve con los
SONAME ya instalados `libwayland-client.so.0` y
`libwayland-server.so.0` (esta última solo para las pruebas). En el equipo
de preparación, libwayland-client0 amd64 era 1.24.0-2.

Desde el directorio de los archivos fuente, con `apt`, `dpkg-deb`, `cc`,
`sha256sum`, Python 3.9 o posterior:

```sh
umask 077
paquetes=$(mktemp -d)
( cd "$paquetes" &&
  apt download libwayland-dev=1.24.0-2 libwayland-bin=1.24.0-2 wayland-protocols=1.47-1
) &&
manifiesto="$PWD/PAQUETES-UBUNTU-AMD64.sha256" &&
( cd "$paquetes" &&
  sha256sum -c "$manifiesto" &&
  mkdir root &&
  for archivo in *.deb; do dpkg-deb -x "$archivo" root || exit; done
) &&
sh compilar.sh "$paquetes/root"
```

El directorio creado se indica como `CAPTURA_DIR=...`. Los XML oficiales
de [xdg-shell](https://gitlab.freedesktop.org/wayland/wayland-protocols/-/blob/1.47/stable/xdg-shell/xdg-shell.xml)
y [presentation-time](https://gitlab.freedesktop.org/wayland/wayland-protocols/-/blob/1.47/stable/presentation-time/presentation-time.xml)
generan cabeceras y código con `wayland-scanner 1.24.0` local. El código
generado, paquetes y binarios quedan fuera de la entrega versionable.
Los hashes están ligados a la distribución y arquitectura indicadas.

## Prueba sin escritorio

```sh
python3 -B test_captura.py "$CAPTURA_DIR" /ruta/a/presentacion.py
```

La prueba no hereda sockets ni variables de sesión: crea su propio
`XDG_RUNTIME_DIR` temporal, arranca el compositor de prueba en ese socket
privado y comprueba el circuito C→protocolo→JSONL→analizador. El servidor de
prueba no utiliza DRM, GPU ni una sesión de pantalla. Se cubren ausencia de
sesión, conector erróneo, presentación, descarte, secuencia cero y timeout
sin emitir una salida incompleta. Las regresiones de salida objetivo cubren
resolución con frecuencia constante, cambio de refresco, escala entera,
repetición del mismo modo, cambios intermedios que se cancelan dentro del mismo
lote y un lote sin `done`. Los tiempos se generan en el compositor
de prueba y **no** son mediciones del Slimbook/KWin ni de sus pantallas.

## Medición nativa posterior

Ejecutar solo en una ventana acordada, desde la sesión gráfica Wayland. Usar
`kscreen-doctor -o` para identificar localmente el conector, sin publicar la
salida bruta. No simular ni deducir VRR de la frecuencia nominal.

```sh
umask 077
traza=$(mktemp)
"$CAPTURA_DIR/capturar-presentacion" --salida eDP-1 --segundos 10 --espera 8 >"$traza" &&
python3 -B /ruta/a/presentacion.py "$traza"
```

Durante la espera, colocar la ventana completamente en el monitor elegido.
Se requiere pertenencia Wayland exclusivamente a la salida indicada al
empezar. Posicionar la ventana por API no se intenta. Repetir con otro
conector y conservar muestras separadas; realizar cinco ensayos por
condición comparable. Sin frecuencia fija verificada, no se emite el
indicador de cadencia nominal tardía. Si se ha constatado la frecuencia
fija del ensayo, no solo el modo nominal, puede añadirse
`--frecuencia-fija-verificada`. Los conectores no se incluyen en el JSONL.

En el modo original, el cliente usa dos búferes XRGB8888 reutilizables
y mantiene a lo sumo un feedback pendiente; espera callback de frame y
feedback antes del siguiente envío. La variante experimental explícita
se documenta en [RITMO-Y-PANTALLAS.md](RITMO-Y-PANTALLAS.md). Esto mide la cadencia efectiva **de ese cliente controlado**,
no el máximo renderizado de KWin; el cliente puede limitarla. El timestamp
de envío se toma en `CLOCK_MONOTONIC` inmediatamente antes de encolar el
commit, seguido de flush; si el flush de un commit medido no es inmediato,
se invalida el ensayo. Se aceptan solo feedbacks en el mismo reloj.
Si cambia durante la captura el ancho, alto, refresco nominal o escala entera
de la salida objetivo, desaparecen interfaces o el operador cierra la ventana,
se invalida el ensayo. Modo CURRENT y escala se preparan como un lote y solo
se aplican en `wl_output.done`; la escala por defecto del protocolo es 1.
Un lote incompleto al iniciar o terminar impide emitir el ensayo. La repetición
de propiedades iguales y los estados intermedios dentro de un mismo lote no
son cambios efectivos. La pertenencia mantiene sus épocas independientes.
Esto no acredita estabilidad de transformaciones, escala fraccionaria, VRR
ni demás propiedades ajenas a esos cuatro campos. El JSONL v1 conserva el
nominal de la única condición aceptada; #11/#16 no deben inferir estabilidad
solo de la cabecera y #17 ha de preservar estas guardas. Un feedback que no
llega en el tiempo de drenaje se trata como prueba incompleta, **no**
como descarte. Solo interpretar stdout tras verificar salida 0. Si se
detecta un fallo de escritura, stdout podría contener un prefijo inválido.

En el [feedback upstream exacto de KWin 6.6.7](https://raw.githubusercontent.com/KDE/kwin/v6.6.7/src/wayland/presentationtime.cpp),
`seq` es cero y no se emite `sync_output` en ese camino. El cliente atribuye
mediante `wl_surface.enter/leave`; ante cambios entre envío y respuesta,
alimenta la fila con pertenencia desconocida. Un `sync_output` contradictorio
también anula la atribución. No se usa la secuencia para contar vblanks,
ni se infiere activación de VRR ni direct scanout de flags ausentes.
La latencia medida es envío→presentación del búfer, no entrada→fotones.

Validación del ensamblado con [el analizador de la PR #11](https://github.com/CarlosUrda/Archivos-Configuracion/pull/11).
El ejecutable no depende de la PR #11 en tiempo de ejecución; la prueba integral requiere ese analizador.
Véase también la [observación pasiva de KWin y plan de ensayos](KWIN-ESTADO-Y-ENSAYOS.md).

Ver [KWin, estado y ensayos](KWIN-ESTADO-Y-ENSAYOS.md). El analizador original
sigue siendo válido para trazas sin etiqueta; ambos modos explícitos requieren
[el analizador actualizado de la PR #16](https://github.com/CarlosUrda/Archivos-Configuracion/pull/16).
