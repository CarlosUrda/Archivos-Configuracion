# Archivos-Configuracion — Neovim R2 para Windows x64 (NEOVIM-WIN-001)

Prototipo para auditoría. Este perfil parte de la integración auditada
**14c3a8712ad374a1fd20fa315423667cc7724433**. No se instaló en Windows de destino.
Las pruebas bajo Wine no sustituyen Windows 11 Pro x64, NTFS real ni su HDD.

## Arquitectura

Una fuente de configuración: [R2 común](../../lenovo/neovim/nvim/).
El nombre histórico del directorio no implica que haya dos copias. Los únicos
archivos específicos del runtime Windows son `dev/windows_path.lua` y
`dev/windows_tools.lua`; `dev/platform.lua` selecciona la plataforma. Los
instaladores y los stocks de archivos descargables son específicos de plataforma.
La capa Linux conserva los atajos, la admisión por raíz, la confianza persistente y
el formato de sus registros. Este cambio Git no modifica las instalaciones Linux.
La instalación experimental Windows es independiente de un eventual Neovim normal:
no cambia PATH, registro, GCM, política de ejecución, asociaciones, ni perfiles de
PowerShell. No integra asistentes de IA.

| Capacidad | Windows propuesto | Estado de verificación |
|---|---|---|
| Editor, temas, atajos, búsqueda | R2, lazy.nvim (sin instalación ni sondeo al arrancar), rg fijo, terminal PowerShell sin perfiles, win32yank del ZIP | Editor y atajos esenciales comprobados bajo Wine; terminal/portapapeles de Windows pendientes |
| Python | Python x64 3.13 revisado, venv fijo, pylsp, Ruff, debugpy y Pytest 9.2.0, sin activar venv del proyecto en Windows | 30 ruedas fijadas por hash y plataforma; arranque LSP/DAP y fixture Pytest nativos pendientes |
| AutoHotkey v2 | Detecta `.ahk`, thqby LSP 3.1.3 vía Node/stdio sin instalar VS Code; `:DevAhkValidate` ejecuta `/Validate` solo en fichero sintético/proyecto confiable | Bundle y argumento comprobados estáticamente; IntelliSense, diagnósticos y prueba funcional nativa pendientes |
| PowerShell | `.ps1/.psm1/.psd1`, PSES 4.7.0 vía PowerShell 7/stdio, PSScriptAnalyzer incluido; `:DevPsParse` usa el parser, no ejecuta el script editado | Sintaxis de los scripts PowerShell verificada en PowerShell 7 Linux; sesión PSES, análisis y terminal nativos pendientes |
| C/C++/CMake | clangd, LLVM-MinGW, CMake/Ninja/CTest; formateo vía clangd cuando no hay clang-format | 23 gramáticas Windows x64 cargadas en Wine; compilación de proyectos y PSES/Python no acreditados en Windows nativo |
| JS/TS, Web, JSON/YAML, Markdown, Bash | Mismos servidores Node y Prettier; entradas JS directas, nunca los `.cmd` de npm | Paquetes fijados por el lock común; validación por lenguaje en Windows pendiente |
| Lua, TOML, SQL y Dockerfile | LuaLS, StyLua, Taplo, SQLFormat y parsers de R2 | Carga de gramáticas en Wine; integración de cada herramienta pendiente |
| Git | MinGit 2.52 aislado, sin red/credenciales, Gitsigns y comandos de lectura de R2; GCM y push siguen en la terminal habitual | Guardas Linux comprobadas; adaptador y handling NTFS/Windows pendientes en Windows nativo |

No se habilita attach DAP, depuradores AHK/C en Windows ni depuración PowerShell por
named pipes en este prototipo. PSES por stdio no proporciona esa interfaz.
Zsh, GDB, ShellCheck/shfmt externos y Make no se suministran en Windows. Los
respectivos patrones de edición no se pierden; se mantienen en Linux. Bash LSP
puede necesitar un shell de proyecto adicional para ciertas acciones. El uso de
CMake en Windows no requiere Make. Sin instaladores de plugins al arrancar ni
escrituras en el perfil habitual.

### Confianza y coste de E/S

No se construye una base de confianza persistente en Windows. Cada instancia
requiere `:DevTrustProject` y puede revocar con `:DevUntrustProject`;
reiniciar pierde el permiso. Las entradas usan volumen e identificador completo
del directorio obtenidos mediante handle de Windows; la ruta física devuelta
debe coincidir y no sustituir la identidad. Rechaza UNC, raíz de unidad,
dispositivos, ADS, rutas ambiguas, reparse points, alias no canónicos,
enlaces duros en ficheros, volúmenes no fijos/no NTFS y directorios con
sensibilidad a mayúsculas especial. Si una API devuelve error o no acredita el
objeto, no se confía. Sin script local `.nvim.lua`. Un proyecto confiable
puede ejecutar código de manera explícita: **no es un sandbox** ni protege
frente a sustitución hostil por el mismo usuario después de iniciar el
proceso. Una revocación en una instancia no gestiona sesiones independientes;
cada una parte sin permisos.

El instalador usa una raíz privada en LocalAppData, propietario por SID y DACL
protegida para usuario/SYSTEM; rechaza acceso de escritura de otros principales
fuera de su perímetro. Rechaza reparse points en la ruta y los directorios
inmutables. MinGit se ejecuta con el adaptador de R2 y confines propios; el
proxy se usa para aprovisionar, no abre red a Git interno. Pytest usa un ini
vacío privado creado con exclusividad en el estado del perfil cuando no hay
configuración local validada, sin importación de ancestros ni plugins
automáticos, y aplica la guarda de conftest de R2, con chequeo de reparse.
Los servidores se preparan localmente, se resuelven de manera diferida al abrir
un proyecto confiable y no reciben permiso desde PATH del proyecto. Los
servicios que no existen no se inician. Node/TS conserva límite de memoria,
carga diferida y sin descarga automática de tipos; compilar las gramáticas
se realiza una vez por versión, con dos trabajos.

## Prueba personal en Windows

Descarga la revisión exacta y verifica SHA-256 con la instrucción fijada en el
comentario de entrega de la PR. No uses «Download ZIP» de una rama flotante.
No ejecutes scripts de este perfil en una sesión elevada. No se toca el PATH,
las asociaciones, la política de ejecución ni la configuración de otro Neovim.

En una ventana PowerShell x64, desde la raíz de la revisión descargada y
verificada (ajusta la ruta al **Python x64 3.13 que ya tienes instalado**):

```powershell
cd perfiles/windows/neovim
.\Gestionar-R2.ps1 -Accion Instalar -Python 'C:\Ruta\A\Python313\python.exe'
.\Gestionar-R2.ps1 -Accion Abrir -ArgumentosEditor @('.')
```

**Instalar** hace una comprobación de red, prepara una versión privada nueva,
ejecuta las verificaciones locales y solo activa si todo pasó. No abre Neovim
hasta que se pida `Abrir`. Requiere Windows 11 x64, volumen fijo NTFS,
PowerShell 5.1 o 7 x64 y espacio para la preparación. El perfil se guarda en
`%LOCALAPPDATA%\Neovim-R2`, sin reemplazar ninguno existente. Si la política de
ejecución impide ejecutar scripts, detente y consulta la política autorizada.
No añadas un bypass para pasar la prueba.

**Si necesitas proxy manual:** añade a **Instalar** `-Proxy 'http://proxy:puerto'`.
Puedes ejecutar antes (no escribe perfil) `-Accion Diagnosticar -Proxy
'http://proxy:puerto'`. Comprueba HTTPS separado en PowerShell y curl para
los orígenes de instalación, no acredita permisos de todos los archivos ni
el uso de npm/pip. Si PowerShell necesita autenticación integrada admitida,
añade `-ProxyCredencialesWindows` también. No pongas usuario o contraseña en
el URI. pip, npm y curl no heredan credenciales de GCM ni garantizan el mismo
esquema de autenticación integrada; si alguna etapa recibe un 407 no se activará.
No se desactiva TLS ni se cambian certificados. Las variables de la operación se
restauran al terminar.

**Si falla:** copia el nombre de la etapa y su error, sin direcciones privadas,
credenciales o rutas de documentos. La versión anterior queda intacta. Para
repetir tras resolverlo, añade `-Version r2-win-002` a Instalar; no se reusa una
preparación parcial. Para decidir manualmente cuándo activar en vez de hacerlo
junto, se conservan las acciones `Preparar`, `Verificar` y `Activar` con el mismo
`-Version`.

**Volver atrás:** cierra el editor y ejecuta
`.\Gestionar-R2.ps1 -Accion Revertir`. Devuelve el lanzador privado a la versión
anterior verificada. Si solo instalaste una, desactiva el lanzador; puedes
reactivarla con `-Accion Activar`. No borra ni sobrescribe perfiles ni herramientas
globales.

Preparar obtiene ZIP/versiones por URL HTTPS y hash, plugins del pin común por
archivo y huella, Python por wheels x64 3.13 con hashes exactos, npm con
integridad/pin y sin scripts, gramáticas por los hashes de fuentes R2. Genera
un manifiesto de ruta/huella de la versión; los locks incluyen hashes publicados
por GitHub Releases/PyPI/Node y las huellas de primera descarga oficial de Taplo y
archivos de plugin. No afirma que los DLL compilados en toolchains distintos
deban ser bit a bit idénticos. Presupuesto inicial prudente: varios GiB transitorios
para PSES, LLVM y Python; medir capacidad antes de preparar en HDD.

No muevas un venv preparado a otra ruta. Activar cambia solo el puntero mediante
reemplazo en el mismo volumen, con bloqueo de gestión y vaciado previo del
fichero. No se afirma recuperación ante corte de corriente; inspecciona las
versiones y vuelve a verificar antes de reactivar.

## Evidencia y prueba personal pendiente (CP-ED-0012)

Ver [resultados](RESULTADOS.md). Leni audita independientemente el código y las
evidencias disponibles. No se exige VM ni laboratorio Windows previo. Carlos
descargará y ejecutará personalmente la prueba de Windows de destino; no se
autoriza aquí el merge automático, la instalación remota ni la acreditación
funcional nativa por inferencia. Quedan pendientes en su entorno NTFS/ACL/FileId,
proxy, LSP/DAP, terminal, instalación/rollback y rendimiento, sin fingir resultados.

`pruebas/Integracion.ps1` genera solo un fixture sintético, con CMake desde raíz
limpia, rechazo de junction, SQL y Pytest con archivos normales y hardlinks.
La configuración y los conftest requieren un único enlace, archivo regular,
identidad consistente entre metadatos de ruta y descriptor, y encierro dentro
del proyecto. Valores de identidad o nlink desconocidos se rechazan. Se
descartan tests regulares multienlace de la colección; la protección no impide
que código confiable importe deliberadamente otros módulos.

`pruebas/Medir.ps1 -Perfil <directorio>` compara `--clean` y R2, mide pared,
RSS/CPU observadas e I/O de Win32 si el proceso expone los contadores. El
primer arranque observado no equivale a caché fría garantizada. No alterar los
perfiles operativos ni la caché del SO.

### Árboles sellados y estado durante el uso

La verificación sigue cubriendo todos los archivos de `config`, `data` y
`nvim-win64`, incluidos los ejecutables y cualquier archivo agregado: no se
permite una excepción para `__pycache__`. `-B` se pasa antes de `-c`/`-m` a
Python, también con `-I`. Debugpy usa ese control en el adaptador y el
depurado; el launcher hereda la prohibición de generar bytecode del adaptador.
El ini neutro temporal de Pytest, los logs de PSES/LuaLS, los metadatos de LuaLS
y la caché de análisis de módulos PowerShell se dirigen al estado; Node inicia
sin compilación persistente. Lazy desactiva en Windows las cachés Lua ejecutables y el caché de paquete,
Tokyonight desactiva su caché propia, y Telescope/DAP guardan histórico/logs fuera de los árboles
sellados. Instalar o actualizar plugins o parsers manualmente desde Neovim sí
cambia la versión y se rechaza al verificar: usar una revisión nueva del
gestor. La verificación vuelve a comprobar el sello después del uso sintético
y antes del retorno a una versión anterior.
