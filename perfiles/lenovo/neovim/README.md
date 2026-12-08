# Neovim Lenovo — configuración revisada (R2)

Perfil Lua para Neovim 0.13-dev en Ubuntu 24.04 x86-64. Líder Espacio, números relativos, indentación de 4 por defecto y tema Tokyo Night; EditorConfig prevalece por proyecto. Arranca sin pedir red ni descargar componentes. Usa nueve plugins funcionales, Plenary como dependencia y lazy.nvim como gestor. El perfil no incluye la configuración antigua, sesiones reales, diarios de uso, cachés, herramientas binarias ni credenciales.

## Estructura

- `nvim/init.lua`: composición.
- `nvim/lua/dev/options.lua`: opciones y proveedores.
- `keys.lua`: mapa de atajos, exploración, búsqueda y terminal.
- `events.lua`: resaltado Tree-sitter, plegado y protección de archivos >1 MiB.
- `plugins.lua`: plugins, pins, carga diferida y tema.
- `tools.lua`: búsqueda de ejecutables del perfil; sin modificar PATH externo.
- `lsp.lua`: registro de servidores, límites y atajos por buffer.
- `quality.lua`: formato, análisis, pruebas, compilación y conflictos Git.
- `debug.lua`: DAP para Python y C/C++.
- `projects.lua`: raíz Git, sesiones y vistas Git.
- `trust.lua`: autorización local, específica de la raíz real.
- `locks/`: plugins por commit, gramáticas por revisión y hashes de archivos fuente, npm con integridad, Python con hashes, paquetes Ubuntu y archivos de distribución con hashes.
- `bin/`: creación de un perfil aislado; no sustituye la instalación.
- `pruebas/`: proyectos sintéticos y comprobaciones reproducibles.
- `informes/`: auditoría, evidencias, rendimiento y límites.

## Uso seguro

Abre un archivo del proyecto. En una raíz que hayas revisado, ejecuta `:DevTrustProject` y vuelve a abrir el archivo con `:edit` o reabre Neovim. Esto permite iniciar el LSP del lenguaje y habilita los comandos que pueden ejecutar código/configuración del proyecto. En repositorios ajenos o pendientes de auditoría no lo hagas. `:DevUntrustProject` revoca la confianza y detiene los clientes de esa raíz. La confianza es local, no se publica ni se importa con una configuración. Un repositorio con cambios de procedencia debe revisarse antes de reutilizar la confianza; este registro no es un sandbox.

Un archivo grande no activa LSP ni Tree-sitter. Clangd no indexa el proyecto en segundo plano, usa un hilo y trabaja con el archivo abierto; TypeScript usa un límite orientativo de 384 MiB para tsserver. Añade `compile_commands.json` o `compile_flags.txt` a un proyecto C/C++ cuando sus flags no sean triviales. No se usa un LSP para el HOME ni para `/`; se omiten `.venv` y `node_modules`. No se ejecutan `.nvim.lua` ni comandos de compilación o pruebas al abrir un proyecto no confiado; Make, Pytest, formato y depuración son acciones manuales. Un servidor autorizado puede consultar su proyecto y sus dependencias; no es aislamiento frente a código malicioso. La descarga de símbolos de GDB se desactiva; TS no busca tipos automáticamente y YAML no consulta SchemaStore.

La pantalla inicial enseña los atajos esenciales si arrancas sin archivo; reábrela con `:DevHome`. Espacio trae el menú de atajos con which-key. Los nombres de iconos requieren la fuente Nerd Font instalada en el terminal (FiraCode Nerd Font ya existe en este Lenovo); usa `NVIM_ICONS=0 nvim` si la terminal remota no los muestra. Para pegar desde Wayland, `"+p`; para copiar, `"+y`. No se reemplaza el registro por defecto ni se copia contenido al portapapeles de forma implícita. En SSH sin compositor/portapapeles local, usa los registros de Vim; no se ha habilitado OSC52 silenciosamente. La terminal integrada usa Zsh y permite lanzar manualmente `codex` si está en PATH; el perfil no configura, inicia ni lee credenciales de Codex o Copilot.

## Atajos propios

| Área | Teclas |
|---|---|
| Archivos | `Espacio e` explorador; `ff` archivos, `fg` texto, `fw` palabra, `fb` buffers, `fr` recientes, `fm` marcas, `fh` ayuda, `fk` mapa |
| Símbolos | `Espacio fs/fS` documento/proyecto; `gd` definición, `gD` declaración, `gi` implementación, `gr` referencias, `K` documentación; Espacio `lt` tipo, `lr` renombrar, `la` acciones, `ls` firma |
| Diagnóstico | Espacio `xx` panel, `xd` detalle; `[d` y `]d` anterior/siguiente |
| Proyecto | Espacio `po` elegir directorio, `ps` guardar sesión, `pl` cargar |
| Edición | `gcc` comenta; `gc` con movimiento/selección; `Ctrl-v` edición por bloques, `I` inserción múltiple; `za` pliegue, `zR` abrir, `zM` cerrar; `m{letra}` marcar, `'{letra}` ir |
| Completar | `Ctrl-Espacio` solicita al LSP; `Ctrl-n/p` elige; `Ctrl-y` acepta; `Ctrl-e` cancela. Espacio `sn` expande un fragmento LSP explícito; en inserción `Ctrl-j/k` salta entre campos |
| Git | `[h` y `]h` cambios; Espacio `gp` previsualizar, `gb` autoría, `gd` diff, `gl` historial, `gm` abrir etapas del conflicto en modo lectura |
| Código | Espacio `cf` formatea el buffer (no lo escribe); `cl` analiza un archivo guardado; `cw` quita espacios finales explícitamente |
| Ventanas | Nativo `Ctrl-w` con h/j/k/l, `:split`/`:vsplit`; Espacio `bd/bn/bp` borrar/siguiente/anterior buffer; `tn` nueva pestaña |
| Terminal y pruebas | Espacio `tt` abre Zsh, `tm` Make con un hilo, `tu` Pytest; doble Esc vuelve a normal; Espacio `co` abre quickfix, `[q/ ]q` anterior/siguiente |
| Depurar | `F5` iniciar/continuar, `F10` paso sin entrar, `F11` entrar, `F12` salir; Espacio `db` breakpoint, `dx` terminar, `dr` consola, `dh` inspeccionar, `ds` pila, `dv` variables |
| Bloques | `{`/`}` párrafos, `[[`/`]]` secciones según tipo; `Espacio fs` símbolos estructurales |

Atajos con prefijo Espacio se escriben seguidos, por ejemplo Espacio, f, g. Netrw administra archivos, pero ninguna auditoría requiere escribir en un repositorio real. Git se usa para consultar y mostrar el conflicto, no para resolverlo o publicarlo automáticamente. Para C/C++, compila con `-g -O0` y selecciona explícitamente el binario. GDB del Lenovo (15.1) se detiene primero en `main` para evitar una carrera en el alta de puntos; continúa con F5. Para Python usa `.venv/bin/python` cuando existe. Las acciones LSP dependen de capacidades del servidor; e.g., no todos implementan declaraciones o refactorizaciones complejas.

## Cobertura de lenguajes y herramientas

| Lenguaje | Inteligencia / calidad |
|---|---|
| C, C++ | clangd 23.1.0, clang-format 18.1.3, GDB 15.1 DAP, GCC y Make existentes |
| Python | pylsp/Jedi/pyflakes, Ruff, debugpy, Pytest. Las versiones exactas están en el lock Python |
| Lua | Lua Language Server 3.19.2 y StyLua 2.5.2 en formato explícito |
| Bash/sh | bash-language-server, ShellCheck 0.9.0, shfmt 3.8.0; Zsh conserva sintaxis/terminal nativos, no se ejecuta ShellCheck Bash sobre Zsh |
| JS, TS | TypeScript LSP/TypeScript fijados, Prettier; sin ESLint automático ni auto-instalación de dependencias del proyecto |
| HTML/CSS/JSON/Markdown | Servidores VS Code extraídos y Prettier |
| YAML, TOML | yaml-language-server y Prettier; Taplo nativo para TOML |
| CMake | cmake-language-server en entorno Python fijado; CMake y CTest 3.28.3, Ninja 1.11.1 |
| SQL, Dockerfile, Makefile | Detección nativa y gramáticas Tree-sitter. Sin servidor SQL/Docker ni configuración de conexiones o motores externos. Make explícito para compilar |

Los plugins son lazy.nvim (gestor y bloqueo); Tokyo Night (tema); Gitsigns (estado, diferencias y autoría); Lualine (barra); Devicons (iconos opcionales); Treesitter (consultas y gramáticas fijadas); Telescope + Plenary (búsqueda); nvim-dap (depuración); autopairs (pares, carga al insertar); which-key (atajos, carga tras arrancar). Las opciones de portapapeles, comentarios, exploración, quickfix, sesiones, historial y fragmentos aprovechan Neovim nativo. No se incluye Copilot para evitar agentes remotos o procesos residentes sin una petición específica.

Referencias: [LSP nativo](https://neovim.io/doc/user/lsp.html), [lazy.nvim](https://github.com/folke/lazy.nvim), [Telescope](https://github.com/nvim-telescope/telescope.nvim), [clangd](https://clangd.llvm.org/installation), [DAP GDB](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Debugger-Adapter-Protocol.html).

## Comandos nuevos y límites de la revisión

- `:DevCMakeConfigure`, `:DevCMakeBuild`, `:DevCTest` compilan y prueban en la raíz autorizada, sin arrastrar el directorio de otra pestaña. Los resultados van a quickfix. Un proyecto no confiable no puede usar estos comandos.
- `:DevSqlFormat` formatea texto, no ejecuta SQL. `:DevZshCheck` comprueba la sintaxis de un script guardado sin ejecutarlo.
- `:DevSyntaxPath`, `:DevSyntaxParent`, `:DevSyntaxNext`, `:DevSyntaxPrevious` y `:DevSnippets` usan navegación estructural y el catálogo local. No añaden procesos residentes.
- El registro v2 se separa por raíces reales y no importa permisos anteriores. Una raíz movida, reemplazada o distinta requiere revisión. La revocación invalida el permiso para operaciones nuevas y solicita parar las integraciones mediadas; no es una jaula del sistema operativo.
- El Git mediado es de lectura y no depende de filtros configurados por los proyectos. Un comando Git manual en la terminal es responsabilidad del operador.
- Queda fuera JS/TS DAP y no se añaden servidores semánticos SQL/Docker ni tmux. Los motivos y pruebas están en `informes/NEO-005.md`. El perfil nuevo queda separado del que está instalado en el Lenovo.
