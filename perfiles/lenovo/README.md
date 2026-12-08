# Perfil Lenovo: Sway y Waybar

Perfil de referencia para un portátil Linux con Wayland, teclado español y escritorio ligero. Revisado el 8 de diciembre de 2026 a partir de Sway 1.9 y Waybar 0.9.24. No sustituye a los directorios históricos de configuración ni se instala automáticamente.

## Componentes

- [sway/config](sway/config): compositor, espacios de trabajo, mosaico, ventanas flotantes, navegación, reglas de bordes y arranque de Waybar y Mako.
- [waybar/config](waybar/config): barra inferior, lanzadores con iconos, lista de ventanas, audio, red, batería, CPU, memoria, reloj, bandeja y captura.
- [waybar/style.css](waybar/style.css): aspecto visual; contiene reglas históricas de módulos que no todos están activos.
- [waybar/scripts/](waybar/scripts/): scripts ejecutables de iconos y lanzadores. Los antiguos módulos estáticos se conservan como alternativas, aunque no todos están referenciados por la barra actual.

## Sway

| Atajo | Acción |
| --- | --- |
| Super+Intro | Terminal Foot |
| Super+D | Menú Wofi |
| Alt+Tab / Alt+Mayús+Tab | Cambiar foco |
| Super+H/J/K/L o flechas | Desplazar foco |
| Super+1…0 | Seleccionar espacio 1…10 |
| Super+Mayús+1…0 | Trasladar ventana a un espacio |
| Super+Mayús+H/L | Espacio anterior/siguiente |
| Super+Mayús+J/K | Alternar último espacio |
| Super+B / Super+V | División vertical/horizontal |
| Super+S / W / E | Apilado, pestañas, división |
| Super+F | Pantalla completa |
| Super+Mayús+Espacio | Alternar mosaico/flotante |
| Super+Espacio | Alternar foco entre capas |
| Super+R | Modo redimensionado |
| Super+Mayús+C | Recargar configuración |
| Super+Mayús+E / Z | Cerrar sesión / suspender, con confirmación |

Las reglas de ventanas reducen bordes o decoraciones en Firefox, Brave, Telegram, Tuta y ChatGPT, con coincidencias diferenciadas para Wayland y XWayland. Los identificadores de aplicación pueden variar según el paquete. El perfil arranca Waybar y Mako con exec, no exec_always, para evitar matarlos y relanzarlos en cada recarga. Comprobar si la distribución ya arranca estos programas para evitar duplicados. Se elimina la orden histórica pkill sh, que podía afectar a shells ajenos.

## Waybar

La barra tiene lanzadores a la izquierda, tareas en el centro y estado del sistema a la derecha. Los módulos image ejecutan scripts que devuelven una ruta de icono y una etiqueta. Los iconos se leen del sistema o de XDG_DATA_HOME; no se distribuyen imágenes ni binarios.

- Foot, Wofi, Mako, swaybg, swaynag y systemd para el escritorio.
- Firefox, Brave, Caja, Tuta, Calibre, Telegram, ChatGPT, Grimshot y pavucontrol para los lanzadores.
- Iconos MATE/hicolor, FontAwesome y un servidor de audio compatible con el módulo pulseaudio.

Los programas opcionales pueden no estar instalados; quitar o adaptar su módulo. Revisar las rutas de iconos, los ejecutables bajo ~/Programas, el binario /usr/bin/chatgpt y el de Brave. Las opciones de aceleración de Brave son específicas del entorno y deben contrastarse antes de reutilizarlas. Los módulos de red y batería dependen del hardware. El botón de energía solicita confirmación para suspender o apagar: no usarlo como prueba de instalación. El perfil usa pkill -x swaynag únicamente para cerrar diálogos de ese programa; puede afectar a otros diálogos del mismo usuario.

## Instalación y verificación

1. Revisar el perfil y las dependencias, sin instalarlo de forma automática. Hacer copias de seguridad privadas de los directorios ~/.config/sway y ~/.config/waybar (si existen), conservando modos y enlaces. No sobrescribir una configuración de otro equipo.
2. En un directorio de ensayo, comprobar la sintaxis con sway -C -c RUTA/sway/config, python3 -m json.tool RUTA/waybar/config y sh -n sobre cada script .sh. No ejecutar los scripts para comprobar su sintaxis. Los includes de /etc/sway son propios del sistema; revisar su contenido por separado.
3. Tras adaptar las rutas, copiar explícitamente los archivos escogidos a ~/.config/sway y ~/.config/waybar, conservando el permiso ejecutable de los scripts. Las rutas de Waybar presuponen esa ubicación; un ensayo en otro directorio requiere adaptarlas. No ejecutar la copia sobre una sesión operativa sin prever su recuperación.
4. Probar visualmente en una nueva sesión de ensayo, verificando iconos, atajos, tareas, audio y módulos. No se recomienda recargar el archivo histórico de Sway de la raíz: conserva órdenes de terminación de procesos que deben revisarse antes de usarlo.
5. Para volver a la configuración anterior, restaurar las copias privadas y volver a iniciar la sesión cuando sea seguro.

## Alcance de las comprobaciones

El perfil entregado superó la validación Sway -C, JSON y sh -n en su entorno de origen, según el informe de extracción. El JSON y la sintaxis de los scripts también se comprobaron de forma independiente antes de la publicación. No se ha reproducido la sesión gráfica completa en otro equipo; no se garantiza la compatibilidad con todas las versiones ni distribuciones. Se mantiene la variante estable de Waybar con iconos de aplicación, no el experimento de compactación que se revirtió.

Neovim se revisa por separado: no se incluyen cambios de su configuración en este perfil.

## Referencias

- man 5 sway, man 5 sway-input, man 5 sway-output.
- man 5 waybar y manuales de los módulos de Waybar instalados.

Solo se publican configuraciones de referencia y rutas genéricas del sistema; no sesiones personales, credenciales, direcciones privadas, inventarios internos ni informes con datos del equipo.
