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
vacío privado creado con exclusividad junto al Python del perfil cuando no
hay configuración local validada, sin importación de ancestros ni plugins
automáticos, y aplica la guarda de conftest de R2, con chequeo de reparse.
Los servidores se preparan localmente, se resuelven de manera diferida al abrir
un proyecto confiable y no reciben permiso desde PATH del proyecto. Los
servicios que no existen no se inician. Node/TS conserva límite de memoria,
carga diferida y sin descarga automática de tipos; compilar las gramáticas
se realiza una vez por versión, con dos trabajos.

## Reproducir (solo Windows de pruebas autorizado)

Desde un checkout local revisado y de confianza, PowerShell x64, Windows 11 NTFS
local y Python x64 3.13 ya instalado. No usar terminal de administrador ni cambiar
la política de ejecución. Si impide ejecutar scripts, la autorización operativa
debe decidirlo; no se deshabilita desde el instalador.

```powershell
cd perfiles/windows/neovim
.\Gestionar-R2.ps1 -Accion Preparar -Version r2-win-001 -Python C:\Ruta\Revisada\python.exe
.\Gestionar-R2.ps1 -Accion Verificar -Version r2-win-001
.\Gestionar-R2.ps1 -Accion Activar -Version r2-win-001
.\Gestionar-R2.ps1 -Accion Abrir -ArgumentosEditor @('.')
```

Para red autorizada que requiera proxy, añadir a **Preparar** `-Proxy
http://servidor:puerto` (usando la dirección local real), nunca usuario/clave en
el URI. Opcional `-ProxyCredencialesWindows` solo para las descargas HTTPS del
instalador con autenticación integrada admitida por PowerShell; pip/npm/curl usan
las variables de proxy de ese proceso y no reutilizan implícitamente credenciales
de GCM. Si alguna etapa no alcanza su origen mediante la política de red, falla
sin activar nada. No se desactiva TLS; para una CA autorizada usar la gestión
habitual de certificados del entorno. No añadir CA ni proxy reales al repo.

Preparar obtiene ZIP/versiones por URL HTTPS y hash, plugins del pin común por
archivo y huella, Python por wheels x64 3.13 con hashes exactos, npm con
integridad/pin y sin scripts, gramáticas por los hashes de fuentes R2. Genera
un manifiesto de ruta/huella de la versión; los locks incluyen hashes publicados
por GitHub Releases/PyPI/Node y las huellas de primera descarga oficial de Taplo y
archivos de plugin. No afirma que los DLL compilados en toolchains distintos
deban ser bit a bit idénticos. Presupuesto inicial prudente: varios GiB transitorios
para PSES, LLVM y Python; medir capacidad antes de preparar en HDD.

Para actualizar, usar un identificador nuevo y repetir preparación, verificación
y activación. La preparación parcial no se activa ni se reutiliza. No mover un
venv ya preparado a otra ruta. Activar cambia solo el puntero de versión, mediante
reemplazo en el mismo volumen con bloqueo de gestión y vaciado previo del fichero.
Para volver, cerrar el editor y ejecutar `-Accion Revertir`; devuelve la versión
anterior verificada y conserva las dos. Si es la primera versión, dejar de usar
el lanzador: no se cambió la instalación habitual. No se afirma recuperación ante
corte de corriente durante actualización; inspeccionar ambos directorios y volver
a verificar antes de reactivar. No borrar revisiones antes de comprobar retorno.

## Evidencia y puertas pendientes

Ver [resultados](RESULTADOS.md). `pruebas/Integracion.ps1` genera solo un
fixture sintético de prueba; `pruebas/Medir.ps1 -Perfil <directorio>` compara
`--clean` y R2, mide pared, RSS/CPU observadas e I/O de Win32 si el proceso
expone los contadores. El primer arranque observado no equivale a caché fría
garantizada. Ningún instrumento debe alterar los perfiles operativos ni la
caché del SO. Medir en una VM o equipo no corporativo, con su hardware y
restricciones documentados. No fusionar o desplegar hasta auditar específicamente
las garantías NTFS/ACL, Git de lectura sin filtros, preparación/proxy, pruebas
LSP (Python/AHK/PowerShell), Debugpy y reversión. Lo no ejecutado no figura como
favorable.
