# Guía de Vim y Neovim

Manual práctico y referencia de consulta para edición de texto y desarrollo de software en Linux. Reorganiza la chuleta original de este repositorio por conceptos y tareas; incorpora funciones adicionales y corrige algunas imprecisiones. La [chuleta original](chuleta-vi.txt) se conserva intacta como referencia histórica, incluidas sus notas sobre vi, nvi y variantes antiguas.

La guía se centra en Vim moderno y en el núcleo de edición compartido con Neovim. No todas las opciones o interfaces son idénticas entre ambos. Los comandos de plugins no se presentan como comandos nativos. Para confirmar un comando concreto, consultar :help en el editor instalado. En los ejemplos, `<Esc>`, `<CR>`, `<C-x>` significan Escape, Intro y Ctrl+x; [n] es un número opcional, no caracteres que deban escribirse.

## Índice

1. [Modelo de edición y modos](#1-modelo-de-edición-y-modos)
2. [Arranque, archivos y ayuda](#2-arranque-archivos-y-ayuda)
3. [Movimientos y navegación](#3-movimientos-y-navegación)
4. [Operadores y objetos de texto](#4-operadores-y-objetos-de-texto)
5. [Inserción, selección y edición](#5-inserción-selección-y-edición)
6. [Registros, portapapeles, deshacer y macros](#6-registros-portapapeles-deshacer-y-macros)
7. [Búsqueda, expresiones regulares y sustitución](#7-búsqueda-expresiones-regulares-y-sustitución)
8. [Comandos Ex, rangos y filtros](#8-comandos-ex-rangos-y-filtros)
9. [Búferes, ventanas y pestañas](#9-búferes-ventanas-y-pestañas)
10. [Programación: navegación, diagnóstico y diff](#10-programación-navegación-diagnóstico-y-diff)
11. [Opciones y configuración](#11-opciones-y-configuración)
12. [Automatización, recuperación y prácticas](#12-automatización-recuperación-y-prácticas)
13. [Diferencias entre Vim y Neovim](#13-diferencias-entre-vim-y-neovim)
14. [Correcciones y fuentes](#14-correcciones-y-fuentes)

## 1. Modelo de edición y modos

Un **búfer** contiene el texto en memoria; una **ventana** es una vista sobre un búfer; una **pestaña** es una disposición de ventanas. Editar un búfer no modifica el archivo en disco hasta escribirlo. Un mismo búfer puede verse desde varias ventanas.

| Modo | Entrada | Finalidad |
| --- | --- | --- |
| `Normal` | Esc | Componer órdenes de movimiento y edición. |
| `Inserción` | i, a, o, I, A, O | Introducir texto. |
| `Visual carácter` | v | Selección por caracteres. |
| `Visual línea` | V | Selección de líneas. |
| `Visual bloque` | Ctrl-v | Selección rectangular. |
| `Reemplazo` | R | Sobrescribir texto. |
| `Línea de comandos` | :, /, ? | Ex, búsqueda y órdenes de configuración. |

El lenguaje de edición combina un registro opcional, un número, un operador y un movimiento u objeto de texto. Por ejemplo, d2w elimina hasta el destino de dos movimientos w; ci( cambia el interior del paréntesis. Las teclas mayúsculas y minúsculas suelen tener significados distintos.

Esc regresa al modo Normal; Ctrl-[ es equivalente en el núcleo. El punto repite el último cambio, no el último movimiento.

Ayuda: :help vim-modes, :help operator, :help text-objects.

## 2. Arranque, archivos y ayuda

| Comando de terminal | Acción |
| --- | --- |
| `vim archivo / nvim archivo` | Abrir archivo. |
| `vim +42 archivo` | Posicionarse en la línea 42. |
| `vim +/patrón archivo` | Buscar al abrir. |
| `vim -R archivo` | Abrir con readonly; no es una barrera de seguridad. |
| `vim -m archivo` | Desactivar la escritura mediante write; el búfer puede seguir siendo modificable. |
| `vim -M archivo` | Desactivar modifiable y write inicialmente. |
| `vim -o archivos / -O archivos` | Ventanas horizontales / verticales. |
| `vim -p archivos` | Pestañas. |
| `vim -d a b` | Modo diff. |
| `vim -r archivo` | Intentar recuperar el archivo desde un swap existente. |
| `vim -u NONE -N archivo` | Vim sin vimrc personal y en modo nocompatible; útil para aislar problemas. |
| `nvim --clean archivo` | Neovim con configuración limpia. |

| Comando Ex | Acción |
| --- | --- |
| `:e archivo` | Abrir otro archivo. |
| `:e!` | Volver a leer el archivo, descartando cambios del búfer. |
| `:w` | Guardar. |
| `:w otro` | Escribir en otro archivo. No equivale necesariamente a cambiar su identidad. |
| `:saveas otro` | Guardar con otro nombre y editar ese archivo. |
| `:wq / :x` | Guardar y salir; :x solo escribe si se modificó. |
| `:q / :qa` | Cerrar ventana / salir de todas. |
| `:q! / :qa!` | Descartar cambios no guardados en el ámbito correspondiente. |
| `:help tema` | Ayuda específica. |
| `:helpgrep patrón` | Buscar en los archivos de ayuda; resultados en quickfix. |
| `:version` | Versión y características. |

ZZ equivale funcionalmente a :x en modo Normal; ZQ sale sin guardar. Practicar primero en un archivo temporal. No usar la fuerza (!) para evitar mensajes sin comprender su significado.

Aprendizaje guiado: vimtutor (Vim) o :Tutor (Neovim, si está disponible).

## 3. Movimientos y navegación

| Movimiento | Destino |
| --- | --- |
| `h j k l` | Izquierda, abajo, arriba, derecha. |
| `w b e / W B E` | Inicio siguiente, inicio anterior, final; mayúsculas usan WORD delimitada por espacios. |
| `ge / gE` | Final de palabra anterior. |
| `0 / ^ / $` | Inicio físico, primer carácter no blanco, final de línea. |
| `g0 / g^ / g$` | Equivalentes sobre línea visual cuando hay wrap. |
| `gj / gk` | Línea visual siguiente/anterior. |
| `f{c} / F{c}` | Próximo/anterior carácter c en esta línea. |
| `t{c} / T{c}` | Antes/después del carácter buscado. |
| `; / ,` | Repetir f, F, t, T en la misma dirección / opuesta. |
| `%` | Pareja de delimitadores admitida; con número, porcentaje del archivo. |
| `( ) / { }` | Frases / párrafos. |
| `[[ / ]]` | Secciones, según reglas de movimiento. |
| `gg / G / 42G` | Inicio / final / línea concreta. |
| `8\|` | Columna 8. |
| `H M L` | Parte superior, central o inferior de la ventana. |
| `Ctrl-f / Ctrl-b` | Avanzar/retroceder una pantalla. |
| `Ctrl-d / Ctrl-u` | Avanzar/retroceder media pantalla, según scroll. |
| `Ctrl-e / Ctrl-y` | Desplazar vista una línea. |
| `zt / zz / zb` | Colocar línea actual arriba, centro o abajo. |
| ``ma / 'a / `a`` | Marca a; volver a su línea o a su posición exacta (la última usa acento grave). |
| `Ctrl-o / Ctrl-i` | Posición anterior / siguiente de la jumplist. |
| `g; / g,` | Posición anterior / siguiente de cambios. |
| `:jumps / :changes / :marks` | Consultar saltos, cambios y marcas. |
| `Ctrl-^` | Archivo/búfer alternativo. |

Las palabras dependen de iskeyword y del tipo de movimiento; WORD es una secuencia de caracteres no blancos. Los movimientos pueden ser inclusivos o exclusivos y afectar caracteres o líneas; esta distinción determina el alcance de d, c, y. :help motion.txt.

## 4. Operadores y objetos de texto

| Operador | Función |
| --- | --- |
| `d` | Eliminar. |
| `c` | Cambiar: eliminar e iniciar inserción. |
| `y` | Copiar a un registro (yank). |
| `> / <` | Aumentar/reducir sangrado. |
| `=` | Reindentar según configuración. |
| `g~ / gu / gU` | Cambiar caso / minúsculas / mayúsculas. |
| `gq` | Reformatear texto según opciones. |
| `!` | Filtrar líneas mediante un comando externo. |

Duplicar el operador suele operar por líneas: dd, cc, yy, >>, <<, ==, gqq. Algunos objetos son exclusivos de Vim moderno y Neovim, no del vi clásico.

| Objeto | Interior (i) / alrededor (a) |
| --- | --- |
| `iw / aw` | Palabra / palabra con espacios asociados. |
| `iW / aW` | WORD. |
| `is / as` | Frase. |
| `ip / ap` | Párrafo. |
| `i( / a( (también ib / ab)` | Bloque delimitado por paréntesis. |
| `i{ / a{ (también iB / aB)` | Bloque entre llaves. |
| `i[ / a[` | Corchetes. |
| `i< / a<` | Ángulos. |
| `i" / a"` | Comillas dobles. |
| `i' / a'` | Comillas simples. |
| `it / at` | Etiqueta XML/HTML, interior o bloque. |

Ejemplos: diw elimina la palabra sin seleccionar su separador; da" elimina las comillas y su contenido; ci{ cambia el cuerpo del bloque; yip copia el párrafo; =ap reindenta un párrafo. 3dd elimina tres líneas; 2d3w aplica seis movimientos w.

## 5. Inserción, selección y edición

| Tecla Normal | Acción |
| --- | --- |
| `i / a` | Insertar antes/después del cursor. |
| `I / A` | Insertar al inicio no blanco / final de la línea. |
| `o / O` | Abrir línea debajo/encima. |
| `r / R` | Reemplazar carácter / entrar en modo Reemplazo. |
| `s / S` | Sustituir carácter(es) / línea. |
| `x / X` | Borrar carácter actual / anterior. |
| `D / C` | Borrar/cambiar hasta final de línea. |
| `J / gJ` | Unir líneas con tratamiento de espacios / sin añadir o ajustar espacios. |
| `~` | Alternar mayúscula/minúscula. |
| `.` | Repetir último cambio. |
| `Ctrl-a / Ctrl-x` | Incrementar/decrementar número según nrformats. |
| `v / V / Ctrl-v` | Selección por caracteres, líneas o bloque. |
| `gv` | Recuperar selección visual anterior. |
| `o en Visual` | Cambiar el extremo activo de la selección. |

En modo Inserción: Ctrl-w borra palabra anterior, Ctrl-u borra texto insertado hasta el comienzo de la línea o inserción según contexto, Ctrl-t/Ctrl-d cambian sangrado, Ctrl-a inserta el último texto insertado, Ctrl-r {registro} inserta su contenido. Ctrl-n/Ctrl-p buscan candidatos de completado; Ctrl-x Ctrl-o usa omnifunc cuando está configurada.

Edición por columnas: Ctrl-v, extender selección, I, escribir prefijo, Esc. Comprobar el resultado después de salir de Inserción. En visual, : introduce normalmente el rango '<,'> para actuar sobre líneas seleccionadas.

## 6. Registros, portapapeles, deshacer y macros

| Registro | Significado |
| --- | --- |
| `""` | Sin nombre: último yank/delete/change que corresponda. |
| `"0` | Último yank sin registro explícito. |
| `"1 a "9` | Historial de determinados borrados y cambios; no todos los borrados entran aquí. |
| `"-` | Borrado pequeño (normalmente menos de una línea). |
| `"a a "z` | Registros con nombre; mayúscula añade al registro en vez de reemplazarlo. |
| `"_` | Agujero negro; descartar sin modificar los registros normales. |
| `"+ / "*` | Portapapeles / selección, si el editor y el entorno tienen proveedor compatible. |
| `"/` | Patrón de búsqueda anterior. |
| `".` | Último texto insertado. |
| `"% / "#` | Nombre del archivo actual / alternativo. |

"ayy copia una línea a a; "ap pega a; "0p recupera el último yank aunque se haya borrado otro texto; "_dd elimina sin alterar el registro sin nombre. :registers muestra registros; :put a pega como líneas.

u deshace, Ctrl-r rehace; U revierte los últimos cambios en la línea (no es «deshacer ilimitadamente»), :undolist lista ramas del árbol de deshacer; g- / g+ recorren estados anteriores/posteriores por tiempo de cambio. :earlier 10m / :later 10m permiten navegación temporal del historial disponible. undofile conserva el historial entre sesiones cuando está configurado correctamente.

Macros: qa inicia grabación en a; q termina; @a reproduce; 10@a repite diez veces; @@ repite la última macro ejecutada. Revisar :reg a y ensayar una repetición antes de aplicarla masivamente. :%normal @a aplica la macro a cada línea, pero puede fallar o actuar de forma inesperada si cambia la estructura de líneas. Las macros comparten registros y no deben confundirse con los mappings.

## 7. Búsqueda, expresiones regulares y sustitución

/patrón busca hacia delante; ?patrón hacia atrás; n repite en la dirección original, N en la contraria; * y # buscan la palabra bajo el cursor. q/ y q? abren el historial de búsqueda; q: abre el historial de comandos. :noh quita el resaltado hasta la próxima búsqueda.

:set incsearch hlsearch ignorecase smartcase es una combinación habitual; smartcase tiene efecto con ignorecase. nowrapscan impide volver al comienzo/final al alcanzar el otro extremo.

Vim tiene su propio dialecto de regex. No copiar sin adaptación expresiones de Python/PCRE.

| Patrón Vim (magic habitual) | Semántica |
| --- | --- |
| `. / \_.` | Cualquier carácter salvo salto / también salto. |
| `^ / $` | Inicio / final de línea. |
| `[abc] / [^abc]` | Clase positiva / negativa. |
| `[[:alpha:]]` | Clase POSIX. |
| `* / \+ / \?` | Cero o más / uno o más / cero o uno. |
| `\{n,m} / \{-}` | Repeticiones acotadas / mínimo posible. |
| `\(patrón\) / \%(...\)` | Grupo capturante / no capturante. |
| `\1 ... \9` | Referencias a grupos capturados. |
| barra inversa seguida de barra vertical | Alternancia. |
| `\< / \>` | Límites de palabra, según iskeyword. |
| `\d / \s / \w` | Dígito / blanco / carácter de palabra del dialecto. |
| `\k` | Carácter de palabra según iskeyword. |
| `\c / \C` | Ignorar / respetar caso explícitamente. |
| `\zs / \ze` | Fijar inicio / final de la coincidencia devuelta. |
| `atom\@= / atom\@!` | Aserción positiva / negativa hacia delante. |
| `atom\@<= / atom\@<!` | Aserción positiva / negativa hacia atrás. |
| `\v / \V` | Very magic / very nomagic para el resto del patrón. |
| `\%>10l / \%<20l` | Restringir a líneas mayores/menores que el límite. |

Ejemplo de alternancia: `foo\|bar` busca foo o bar.

En el reemplazo: & representa la coincidencia completa; \1 representa la primera captura; \r inserta un salto de línea; \u/\l cambian el siguiente carácter y \U/\L actúan hasta \E. En patrón, \r significa retorno de carro, no salto de línea; buscar saltos con \n o átomos \_.

| Comando | Resultado |
| --- | --- |
| `:s/viejo/nuevo/` | Primera coincidencia de la línea actual. |
| `:%s/viejo/nuevo/g` | Todas las coincidencias por línea en todo el búfer. |
| `:%s/viejo/nuevo/gc` | Igual, pidiendo confirmación. |
| `:%s/viejo/nuevo/gn` | Contar coincidencias sin reemplazar. |
| `:'<,'>s/viejo/nuevo/g` | Sustitución en líneas seleccionadas visualmente. |
| `:%s#ruta/antigua#ruta/nueva#g` | Delimitador alternativo. |
| `:%s/\s\+$//e` | Eliminar blancos finales; e evita error si no hay coincidencias. |
| `:%s/\v([[:alpha:]]+), ([[:alpha:]]+)/\2 \1/gc` | Intercambiar dos grupos, con confirmación. |
| `:%s/\v(foo)(bar)/\1-\2/g` | Insertar separador entre capturas. |
| `:%s/patrón/\=expresión/g` | Reemplazo mediante expresión Vimscript; consultar :help sub-replace-expression. |

& en Normal repite la última sustitución en la línea actual sin conservar flags; :&& repite conservando flags. :~ usa el último patrón de búsqueda y el reemplazo de la última sustitución. Confirmar los flags y la opción gdefault cuando los resultados difieran.

Ayuda: :help pattern, :help /magic, :help :substitute, :help sub-replace-special.

## 8. Comandos Ex, rangos y filtros

Un rango describe líneas, no bytes. . es la actual, $ la última, % equivale a 1,$, '< y '> delimitan la última selección visual. Los desplazamientos +n y -n se aplican respecto a la dirección que acompañan. La coma separa direcciones; el punto y coma cambia la línea de referencia antes de evaluar la dirección siguiente. :help :range.

| Comando | Acción |
| --- | --- |
| `:42` | Ir a línea 42. |
| `:10,20p` | Mostrar líneas 10 a 20. |
| `:10,20d` | Eliminar esas líneas. |
| `:10,20y a` | Copiar a registro a. |
| `:10,20t$` | Copiar al final del búfer. |
| `:10,20m0` | Mover al principio del búfer. |
| `:10,20j` | Unir líneas del rango. |
| `:g/patrón/p` | Mostrar líneas que coinciden. |
| `:v/patrón/p` | Mostrar líneas que no coinciden. |
| `:g/patrón/d` | Eliminar líneas coincidentes. |
| `:g/patrón/s/uno/dos/g` | Sustituir dentro de las líneas coincidentes. |
| `:%sort` | Ordenar líneas en el editor. |
| `:%sort u` | Ordenar y eliminar duplicados. |
| `:normal! gg` | Ejecutar teclas Normal ignorando remapeos. |
| `:10,20normal! I//` | Insertar // al inicio no blanco de cada línea. |
| `:r archivo` | Insertar contenido después de línea actual. |
| `:r !comando` | Insertar la salida del comando. |
| `:!comando` | Ejecutar comando externo sin filtrar texto. |
| `:10,20!sort` | Reemplazar rango por salida del filtro externo. |
| `:w !comando` | Enviar texto al comando; no equivale a guardar el archivo. |
| `:w >> archivo` | Añadir contenido al final de archivo. |

Los filtros reemplazan texto: verificar el rango, la salida y el estado de la operación. Usar :%sort en lugar de lanzar un proceso cuando su semántica sea suficiente. No ejecutar comandos shell, macros ni configuraciones de origen no confiable.

## 9. Búferes, ventanas y pestañas

| Búferes | Ventanas | Pestañas |
| --- | --- | --- |
| `:ls / :buffers` | `:split archivo` | `:tabnew archivo` |
| `:b número/nombre` | `:vsplit archivo` | `:tabs` |
| `:bn / :bp` | `Ctrl-w h/j/k/l` | `gt / gT` |
| `:bfirst / :blast` | `Ctrl-w w / W` | `:tabnext / :tabprevious` |
| `:b#` | `Ctrl-w p` | `:tabmove` |
| `:bd` | `Ctrl-w q / :close` | `:tabclose` |
| `:args / :argdo` | `Ctrl-w o / :only` | `:tabonly` |

Ctrl-w = iguala tamaños; Ctrl-w +/- aumenta/reduce altura; Ctrl-w >/< aumenta/reduce ancho; Ctrl-w _ / Ctrl-w \| maximiza altura/ancho. Ctrl-w H/J/K/L mueve una ventana al extremo correspondiente; Ctrl-w T la mueve a una pestaña nueva. :new y :vnew crean una ventana con búfer nuevo. :sfind busca usando path. :bdelete no equivale a eliminar un archivo del disco.

:argadd y :argdelete modifican la lista de argumentos, no necesariamente la lista de búferes. :argdo, :bufdo, :windo y :tabdo ejecutan órdenes en ámbitos distintos; revisar primero el conjunto objetivo y cambios sin guardar. :mksession archivo guarda una sesión según sessionoptions; :source archivo la restaura ejecutando comandos, solo si es de confianza.

Ayuda: :help windows.txt, :help buffers, :help tabpage.

## 10. Programación: navegación, diagnóstico y diff

| Función | Comandos nativos |
| --- | --- |
| Buscar definición mediante tags | `Ctrl-], :tag nombre, Ctrl-t, :tags, :tselect. Generar tags con ctags compatible y revisar su configuración.` |
| Abrir archivo bajo cursor | `gf, Ctrl-w f; depende de path/suffixesadd.` |
| Definición local por búsqueda textual | `gd; no sustituye un análisis semántico.` |
| Búsqueda en archivos | `:vimgrep /patrón/j **/*.c; limitar ámbito a archivos pertinentes.` |
| Resultados globales | `:copen, :cnext, :cprevious, :cfirst, :clast, :cclose.` |
| Resultados de ventana | `:lopen, :lnext, :lprevious, :lclose.` |
| Compilación | `:make, makeprg, errorformat y quickfix. Verificar el comando externo antes de ejecutarlo.` |
| Formato/sangrado | `=, gg=G, gq, formatoptions, textwidth; comprobar reglas del lenguaje.` |
| Plegado | `za, zo, zc, zR, zM; foldmethod y foldlevel.` |
| Diff | `vimdiff a b, :diffthis, :diffoff, :diffupdate, ]c/[c, :diffget, :diffput.` |
| Terminal integrada | `:terminal en versiones que la ofrecen; modos y salida varían entre Vim y Neovim.` |

En un conflicto Git, distinguir LOCAL, BASE, REMOTE y MERGED según el mergetool; no asumir que la ventana izquierda es siempre la rama propia, especialmente durante un rebase. Guardar la resolución, revisar git diff y git status desde una terminal y ejecutar las pruebas correspondientes. Un editor diff no autoriza la fusión.

El lenguaje LSP, los árboles sintácticos Tree-sitter y los completadores modernos se tratan como capacidades adicionales, con dependencias y versiones propias. Véase sección 13.

## 11. Opciones y configuración

:set opción activa una booleana, :set noopción la desactiva, :set opción! la invierte, :set opción? consulta, :set opción& restaura el valor por defecto de esa opción; :set muestra valores no predeterminados y :set all muestra todas. :setlocal afecta al ámbito local si existe; :setglobal cambia el valor global. :verbose set opción? indica dónde se estableció (cuando se dispone de esa información).

| Grupo | Opciones útiles |
| --- | --- |
| Vista | number, relativenumber, cursorline, showmode, ruler, laststatus, list, listchars, wrap, sidescroll. |
| Búsqueda | incsearch, hlsearch, ignorecase, smartcase, wrapscan, magic. |
| Sangrado | tabstop, softtabstop, shiftwidth, expandtab, smarttab, autoindent, smartindent. |
| Formato | textwidth, wrapmargin, formatoptions, fileformat, fileencoding. |
| Recuperación | swapfile, directory, undofile, undodir, backup, writebackup. |
| Búferes | hidden, autowrite, autowriteall; atención a escrituras automáticas. |
| Ventanas | winheight, winwidth, equalalways, eadirection, splitbelow, splitright. |
| Sintaxis | filetype plugin indent on; syntax enable (Vimscript). |
| Palabras | iskeyword, isident, isfname, isprint. |

Ejemplo: :set tabstop=4 shiftwidth=4 softtabstop=4 expandtab. tabstop define ancho visual de tabulador real; shiftwidth define el paso de sangrado; softtabstop ajusta la edición con Tab/Backspace; expandtab inserta espacios cuando corresponda. No convertir tabs de un proyecto sin revisar sus convenciones (p. ej. Makefiles).

wrap muestra líneas largas en varias líneas visuales; no inserta saltos. textwidth y wrapmargin pueden insertar saltos durante la edición según formatoptions. nowrapscan se refiere a búsqueda, no a visualización.

Mappings: :nnoremap, :inoremap, :xnoremap limitan modo y evitan recursión; :nmap y :verbose nmap muestran definiciones. :iabbrev crea abreviaturas de Inserción; :iunabbrev las elimina. :map y :map! son formas históricas más generales. :autocmd permite reaccionar a eventos; agrupar en augroup y evitar duplicación al recargar.

No habilitar exrc ni modeline para ejecutar configuraciones de directorios no confiables. Inspeccionar :scriptnames, :messages, :verbose set, :verbose map antes de modificar plugins o configuración. No activar un vimrc ajeno como parte de una prueba de documentación.

## 12. Automatización, recuperación y prácticas

- Para editar repetidamente: intentar primero operador/objeto, después punto, después macro; usar sustitución o :global si la transformación se expresa mejor mediante patrones.
- Para ejecución por lotes, ex -s archivo < script y vim -Nu NONE -n -es -S script son posibilidades; asegurar que el script es de confianza, usar copias de prueba y comprobar retorno y contenido antes de tocar archivos reales.
- Ante un fallo, distinguir swap (recuperación del texto no guardado), backup (copia anterior) y undofile (árbol de cambios). :preserve escribe el estado recuperable en swap; vim -r lista swaps; :recover intenta recuperar. No borrar el swap antes de descartar que otro proceso siga editando.
- Para comparar configuración: lanzar el editor limpio, verificar versión y opciones efectivas, reactivar configuración y plugins por fases. No instalar plugins como efecto secundario del manual.

### Ejercicios reproducibles

Crear un archivo temporal con estas líneas:

~~~text
alpha = 10
beta = 20
alpha = 30
foo(bar)
~~~

1. Ir al inicio (gg), buscar alpha y usar n/N.
2. En la última línea, colocar el cursor dentro de bar; ci(, escribir baz, Esc; u y Ctrl-r.
3. Contar coincidencias con :%s/alpha/gamma/gn; repetir con gc y confirmar una; u para revertir.
4. Copiar primera línea con "ayy y pegar al final con G"ap; comprobar :reg a.
5. Con el cursor en la primera línea, grabar qaI# `<Esc>`jq; probar @a una vez sobre la siguiente línea. La q final termina la grabación. Comprobar el efecto antes de multiplicar repeticiones.
6. Crear una segunda ventana :split y comprobar que las dos vistas pueden compartir búfer; abrir otro archivo mediante :vsplit.
7. Crear dos copias del texto, modificar una y abrirlas con vim -d; recorrer cambios y revisar antes de copiar diferencias.

## 13. Diferencias entre Vim y Neovim

Las órdenes de edición anteriores pertenecen principalmente al núcleo compartido. Diferencias a confirmar con la ayuda de la versión instalada:

| Área | Vim | Neovim |
| --- | --- | --- |
| Configuración habitual | ~/.vimrc o ~/.vim/vimrc, runtime de Vim. | ~/.config/nvim/init.lua o init.vim, salvo personalización XDG/NVIM_APPNAME. |
| Extensión | Vimscript, Vim9script según versión. | Lua integrado (vim.opt, vim.keymap.set, vim.api), Vimscript compatible en gran parte. |
| LSP | Mediante plugins u otras integraciones. | Cliente LSP integrado; precisa servidores/configuración compatibles. |
| Tree-sitter | No asumir soporte nativo equivalente. | Integración nativa; parsers y consultas requieren disponibilidad/configuración. |
| Diagnóstico | Según versión y plugins. | vim.diagnostic y herramientas LSP; comprobar API instalada. |
| Persistencia de historial | viminfo. | ShaDa. |
| Portapapeles en Wayland | Depende de compilación/entorno y mecanismos disponibles. | Proveedor; comprobar :checkhealth y herramientas compatibles como wl-copy/wl-paste si procede. |

La configuración personal de este repositorio se encuentra en [vimrc](vimrc) y [nvim/](nvim/). Se han mantenido intactas en esta revisión: no se ha probado ni cambiado el conjunto de plugins, sus mappings o su compatibilidad. Inspeccionar init.lua, los módulos de configuración y lazy-lock.json antes de hacer cambios.

## 14. Correcciones y fuentes

### Correcciones principales respecto a la chuleta histórica

| Referencia antigua | Aclaración |
| --- | --- |
| :set nowrapscan / :set wrap | wrap controla líneas visuales, wrapscan controla retorno al otro extremo en búsquedas. |
| Ctrl-i anterior, Ctrl-o siguiente | Es al revés: Ctrl-o anterior y Ctrl-i siguiente en la jumplist. |
| vi -m impide modificar búferes | -m desactiva write; -M desactiva también modifiable. |
| :g/patrón como simple movimiento a última ocurrencia | :global selecciona líneas y ejecuta una orden sobre ellas; sin orden explícita usa impresión. |
| :!comando con o sin rango | Sin rango ejecuta; con rango filtra y reemplaza texto. |
| r/R y repetición | r reemplaza caracteres por un carácter; R entra en modo Reemplazo. |
| W/B/E y WORD | No se definen por incluir o excluir puntuación, sino por separación por espacios. |
| \@=, \@<= y demás | Operan sobre el átomo precedente; las aserciones no consumen caracteres y no se limitan a un único carácter. |
| Registros numerados | "0 conserva el último yank pertinente; borrados pequeños pueden ir a "-. |
| U | Restaura cambios de la última línea modificada conforme a line-undo; no es una variante de u con historial ilimitado. |

### Mapa a la fuente original conservada

- [Comandos Ex, opciones, rangos y ventanas](chuleta-vi.txt#L1-L188).
- [Comandos vi: movimientos, edición, macros y visual](chuleta-vi.txt#L189-L368).
- [Arranque desde terminal](chuleta-vi.txt#L369-L395).
- [Expresiones regulares](chuleta-vi.txt#L396-L476).

La fuente histórica contiene detalles específicos de vi/nvi, opciones poco utilizadas y anotaciones experimentales que no se han certificado individualmente como válidas en todos los editores. No se eliminan. Esta guía ofrece la referencia organizada de uso moderno y explicita las divergencias detectadas.

### Referencias primarias y continuación

- Ayuda instalada de Vim: :help usr_toc, :help index, :help quickref, :help motion.txt, :help change.txt, :help pattern.txt, :help options.txt, :help starting.txt, :help quickfix.txt.
- [Documentación Vim](https://vimhelp.org/) y [documentación Neovim](https://neovim.io/doc/user/).
- Próxima revisión: inventariar mappings y plugins reales de nvim/ y vimrc, separar comandos nativos de atajos personales, y ensayar LSP, Tree-sitter, depuración y navegación de proyectos en los equipos autorizados.

Estado: primera reorganización ampliada del 08/12/2026. Referencia abierta a mejoras; no implica que todos los ejemplos se hayan ejecutado en el Lenovo o el Slimbook.
