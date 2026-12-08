# Archivos-Configuracion — Neovim Lenovo R2 para Dirección

La entrega no activa un perfil nuevo. El binario instalado y los 12 archivos de la configuración R1 activa coinciden con la comprobación anterior. Se conserva el respaldo original. Este directorio es independiente de la PR que retira la configuración Lua antigua.

| Hallazgo | Resolución y verificación |
|---|---|
| NEO-001 | Confianza centralizada por raíz real, sin herencia desde enlaces, subproyectos o worktrees. Dos procesos conceden autorizaciones sin perder registros; la revocación se observa desde otra instancia, detiene el LSP y desasocia Gitsigns. No es un sandbox. |
| NEO-002 | Git en lectura con adaptador restringido, sin textconv ni diff externo. Diff del buffer contra blobs crudos. Gitsigns usa diff interno y verifica el archivo y la raíz. Los dos marcadores sintéticos (textconv y clean) quedaron ausentes. |
| NEO-003 | Terminal, Make, Pytest, búsqueda, LSP y depuración trabajan en la raíz correspondiente. Se probaron dos proyectos y dos Git worktrees. Las dos compilaciones CMake se configuraron en paralelo y sus pruebas C y C++ terminaron separadas. |
| NEO-004 | Perfil nuevo creado exclusivamente desde el ZIP de validación y sus instrucciones, sin tomar configuración o herramientas de R1. Se cotejaron 23 archivos de gramáticas y 155 fuentes; dos regresiones demostraron el rechazo de huellas alteradas. Python reubicado en un directorio con espacios: importación de módulos y pip check correctos. CMake, CTest, Ninja, StyLua y clang-format ejecutados desde el perfil. La procedencia y hashes de ambos binarios Neovim están documentados. |
| NEO-005 | CMake/CTest/Ninja, StyLua, formato SQL sin ejecución, comprobación sintáctica Zsh, navegación estructural y catálogo Lua/SQL/Dockerfile/C/C++. SSH no se verificó: autenticación rechazada sin cambiar credenciales. JS/TS DAP, SQL semántico y herramientas Docker avanzadas no se añadieron; decisión justificada en NEO-005. |

## Validación de distribución

Los cuatro directorios instalables y de pruebas publicados (`bin`, `nvim`, `locks` y `pruebas`) coinciden con los extraídos del ZIP de ensayo (salvo la limpieza de espacios finales del auxiliar de medición no invocado) de SHA-256 `3e5f329dd801a7fd6a3eae200caac035911d8c3e71e13b18346c73c250d37a86`. El comando `pruebas/validar-paquete.sh` terminó con código 0: 21 controles base, 12 de seguridad/aislamiento y 8 de ampliación; dos pruebas Python de huellas, entrada y salida TUI y prueba del portapapeles en un Sway virtual. No se usó ningún repositorio real como banco de pruebas.

La ejecución preliminar, mientras se estaban preparando dos perfiles, no llegó a tiempo a CMake LSP ni Python DAP y GDB avisó `notStopped`; no se contó como pasada. La ejecución limpia final sí inicializó CMake LSP y verificó las paradas y pasos de Python DAP y GDB, sin reproducir esos avisos. Se mantienen los límites de GDB 15.1 para rutas complejas/arranque y los avisos ya documentados. La revocación durante el arranque en el ensayo adicional mostró el diagnóstico de acceso denegado, sin iniciar la operación rechazada.

`:checkhealth` se ejecutó en la instalación aislada. Quedaron el aviso de protocolo gráfico no disponible en terminal headless y la ausencia del generador CLI `tree-sitter`, que no es necesario para las 23 gramáticas precompiladas por el instalador. No se equipara la generación de gramáticas a su uso. El portapapeles se probó aparte en el compositor aislado.

## Arranque y memoria aproximada

Siete repeticiones por condición, tras un calentamiento, sin archivo y sin ShaDa, mismo Lenovo y con estado y caché de prueba. Wall time de arranque/salida y pico RSS capturado por GNU time, comparaciones orientativas, no tiempos de sesión con LSP ni garantía de rendimiento.

| Perfil/ejecutable | Mediana | Mediana pico RSS |
|---|---:|---:|
| Perfil R1, binario actual | 182,32 ms | 13.120 KiB |
| Perfil R2, binario actual | 82,18 ms | 13.468 KiB |
| Perfil R2, binario estable v0.12.7 aislado | 198,51 ms | 13.444 KiB |

La estable también arrancó en TUI y reconoció las API y comandos previstos. No se le atribuye la suite completa, que se ejecutó con el binario instalado. Sería razonable evaluar su adopción en otro ensayo completo si Dirección prefiere una versión estable; no se ha sustituido.

## Verificación independiente

Seguir `INSTALACION.md`; `SHA256SUMS` fija todos los archivos de esta entrega. Las trazas incluidas son sintéticas y se han sustituido los prefijos de rutas de ensayo para no publicar datos personales. No se publican el respaldo, los directorios locales, cachés ni binarios.
