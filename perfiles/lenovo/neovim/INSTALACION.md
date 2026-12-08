# Reproducir sin tocar un perfil existente

Requisitos del Lenovo: Ubuntu 24.04 amd64, Python 3.12 con venv, Node 24/npm, Git, curl, tar/unzip, gcc/g++, make y Neovim con `vim.lsp.config` y completado nativo (la versión ensayada es 0.13.0-dev). GDB ≥14 con Python para DAP y wl-clipboard/Sway para portapapeles. El instalador solo crea un directorio nuevo. No usa sudo, no actualiza la base de paquetes ni ejecuta scripts npm. Pulsa Ctrl-C si aparece una dependencia no prevista; no sustituyas automáticamente un paquete que haya desaparecido. Cuenta con aproximadamente 1,2 GiB para distribución extraída, herramientas y descargas. El consumo puede variar. Conserva los archivos de bloqueo.

```sh
sha256sum -c SHA256SUMS
perfil="$HOME/Agentes/Dot/temporal/neovim-auditoria"
bash bin/preparar.sh "$perfil"
bin/nvim-aislado.sh "$perfil"
```

Para fijar el Neovim del anfitrión se anotó su versión observable; el binario no se distribuye. Los locks Python son para Ubuntu amd64/Python 3.12. Los paquetes Ubuntu se descargan usando sus índices; la disponibilidad del paquete exacto puede caducar. Las descargas de clangd/LuaLS se cotejan con los hashes publicados por GitHub; la de Taplo se coteja con la huella calculada en el primer transporte oficial. Las gramáticas se recuperan desde archivado de commits fijados y se compilan localmente: no se presume igualdad binaria entre compiladores distintos. `:Lazy` muestra el estado, pero no se recomienda usar `:Lazy update` para alterar este perfil: actualiza los locks, ensaya de nuevo y distribuye el cambio de forma explícita.

Para adoptar manualmente un perfil reproducido en otro entorno, cierra las sesiones de Neovim, guarda primero configuración, datos y estado y después copia `perfil/config/nvim` y `perfil/data/nvim` a sus destinos XDG. No añadas un segundo perfil sobre los mismos directorios sin backup. El entorno Python se invoca por su intérprete con módulos, y los wrappers recalculan sus rutas. Las herramientas de uso interno sólo se añaden al PATH del proceso Neovim y sus hijos. No se modifican Zsh, Sway, servicios ni los repositorios del usuario.

## Recuperar el Lenovo

El respaldo original está en `~/Agentes/Dot/backups/` con nombre `neovim-2026…Z`, fecha de esta entrega. Contiene la configuración, `~/.local/share/nvim`, `~/.local/state/nvim` y `~/.cache/nvim`. Es privado y no se adjunta. Conserva también los directorios reemplazados en la carpeta de respaldo. Antes de restaurar, cierra Neovim y mueve los directorios actuales a una nueva carpeta privada; no sobrescribas trabajo reciente. Verifica `(cd "$respaldo" && sha256sum -c SHA256SUMS)`. Restaura con `tar -xpf "$respaldo/anterior.tar" -C "$HOME"`. Esta restauración reproduce el estado previo, incluidos sus errores Lua; no debe interpretarse como una reparación de ese perfil. El archivo fue extraído y cotejado en un destino privado separado.

## Regresión reproducible

```sh
paquete="$PWD"
pruebas="$HOME/Agentes/Dot/temporal/neovim-regresion"
bash pruebas/preparar-fixture.sh "$pruebas"
cd "$pruebas"
"$paquete/bin/nvim-aislado.sh" "$perfil" --headless -i NONE '+lua dofile("verify.lua")'
python3 normal_pty.py "$paquete/bin/nvim-aislado.sh" "$perfil"
```

Usa un perfil XDG de prueba, no el principal. El harness inicial exige no haber autorizado antes el proyecto sintético, y luego lo autoriza de forma explícita. Revisa las salidas en pantalla; el proceso devuelve distinto de cero si falla una aserción. El caso del disco/sistema real no forma parte del ensayo.

## Revisión 2: validación completa desde el ZIP

Usa un directorio de pruebas distinto del perfil. El arnés comprueba los prerrequisitos (incluidos GDB Python, make, flock y Zsh), crea proyectos y estado sintéticos y valida seguridad, compilación, depuración y UI por terminal. La prueba Wayland se hace en un Sway virtual con su propio socket y sin tocar el portapapeles de la sesión real.

```sh
sha256sum -c SHA256SUMS
perfil="$HOME/Agentes/Dot/temporal/neovim-r2-auditoria"
ensayo="$HOME/Agentes/Dot/temporal/neovim-r2-pruebas"
bash bin/preparar.sh "$perfil"
bash pruebas/validar-paquete.sh "$perfil" "$ensayo"
```

El binario activo del Lenovo sigue siendo el existente. Para ensayar el candidato estable v0.12.7 por separado, descarga el archivo y comprueba la huella de `locks/neovim-stable.lock`, extráelo en un directorio nuevo y define `NVIM_BIN` con la ruta absoluta de su ejecutable. Ejecuta las pruebas con un estado de perfil nuevo; no copies el directorio de confianza entre ensayos. Para este Lenovo, el binario instalado, su Build ID, el paquete Ubuntu/PPA y el runtime se identifican en `informes/PROCEDENCIA-BINARIO.txt`. No se incluyeron binarios ni entornos virtuales en el ZIP.

Las 23 gramáticas tienen SHA-256 tanto del archivo de fuente fijado como de los 155 archivos individuales bajo `src/`. Ambos se comprueban antes de compilar. El lock no se actualiza al preparar el perfil. Una diferencia de hash o una dependencia no disponible detiene la instalación; no se instala automáticamente una versión alternativa. Solo se fijan Python 3.12 y herramientas Linux x86_64; otros sistemas necesitan locks revisados y otro ensayo. El venv no se activa en el shell: la configuración invoca su intérprete con módulos, y los wrappers utilizan rutas relativas al perfil.

## Subsanación de auditoría de la PR #3

La carpeta padre del perfil debe existir; el instalador crea el último directorio de forma exclusiva y no adopta destinos previos. Cada repositorio de plugin solo se inicia cuando su directorio físico pertenece al perfil. Se comprueban la raíz, el Git dir y el common dir antes de añadir el remoto, y el origen y la revisión fijada no se toman del entorno heredado. El Git del instalador es el ejecutable del sistema, con configuración desactivada, entorno de lista positiva y HTTPS para los plugins públicos. Si la red exige configuración Git adicional, no se incorporan los ajustes implícitamente: usar una red compatible o revisar expresamente el procedimiento. La instalación no es un sandbox de sistema ni protege contra un proceso local con los mismos permisos que sustituya archivos mientras se ejecuta.

El comando `:TestProject` no permite que Pytest busque su configuración por encima de la raíz. Determina el fichero inmediato según Pytest o usa `/dev/null` si no existe uno válido. Los enlaces a configuraciones/conftest no se admiten. Se eliminan variables heredadas Python/Pytest y no se descubren plugins automáticamente; el proyecto ya autorizado puede solicitar uno de forma expresa en su propio fichero o conftest. Eso no aísla el código de pruebas autorizado del sistema. Si el Pytest de un entorno virtual del proyecto no admite estos controles, se informa el error sin relanzar en un modo menos restringido.

Regresiones dirigidas (sin instalar ni descargar dependencias; los directorios de prueba son nuevos):

```sh
bash pruebas/git-entorno.sh
bash pruebas/pytest-config/run.sh "$perfil" "$HOME/Agentes/Dot/temporal/pytest-config-auditoria"
```

La carga automática de `conftest.py` se comprueba antes de cada importación, también en la precarga de directorios `test*`. Se preservan los archivos regulares anidados del proyecto. Los proyectos hijos, los directorios excluidos y los enlaces a directorios no entran en la precarga; un `conftest.py` enlazado que se intente cargar se rechaza. Este adaptador utiliza dos puntos internos de **Pytest 9.2.0**: si el entorno elegido proporciona otra versión, `:TestProject` se detiene y no ejecuta la suite. No es un sandbox de código autorizado ni protege frente a modificaciones concurrentes hostiles del sistema de archivos.

Para la segunda prueba se reutiliza el perfil aislado con la versión bloqueada de Pytest. Ambas regresiones forman parte también de `pruebas/validar-paquete.sh`.
