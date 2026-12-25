# Configuración común de Git en Linux

Esta revisión unifica la configuración histórica de este repositorio con las dos copias coincidentes de gitconfig-comun preparadas el 01/12/2026 para Lenovo y Slimbook. No constituye una lectura de los archivos actualmente instalados en los ordenadores. La firma automática local queda desactivada para commits, pushes y etiquetas hasta una futura autorización expresa del propietario. No se incluyen identidades, tokens ni claves privadas en la versión pública.

## Archivos

- [.gitconfig](.gitconfig): base común, legible y versionada.
- [gitconfig.local.example](gitconfig.local.example): plantilla de opciones privadas; copiar fuera del repositorio como ~/.gitconfig.local y adaptar.
- [GUIA-VIM.md](GUIA-VIM.md): referencia organizada para Vim y Neovim.

## Decisiones de consolidación

| Aspecto | Valor común y motivo |
| --- | --- |
| Editor | Neovim; Vim puede seleccionarse en el archivo local. |
| Finales de línea | core.autocrlf=input y core.eol=lf. No renormalizar repositorios existentes automáticamente. .gitattributes puede fijar reglas específicas. |
| Ramas nuevas | init.defaultBranch=main; no cambia ninguna rama existente. |
| Identidad | user.useConfigOnly=true; nombre y correo explícitos en configuración local. No adivinar identidades. |
| Pull | pull.rebase=merges conserva la estructura de merges al rebasar; no es una política de integración de PR. Una opción branch.<nombre>.rebase puede prevalecer. Se omite branch.autosetuprebase=always para no imponer un rebase booleano en nuevas ramas. |
| Merge | merge.ff=false solicita un commit de fusión incluso cuando sería posible un avance rápido (si hay cambios que integrar); conflictStyle=diff3 incluye el ancestro común. No autoriza fusiones. |
| Push | push.default=upstream conserva el comportamiento histórico; solo es adecuado cuando la rama de seguimiento es el destino pretendido. En caso de duda usar git push --dry-run y un destino explícito; simple es alternativa más conservadora. |
| Diff | renames=true de la configuración reciente. La detección de copias se puede solicitar con git diff -C cuando sea necesaria. |
| Herramientas | Vimdiff para diff y merge. Se conservan las preferencias históricas de no preguntar antes de lanzar el editor por cada archivo. |
| Firma | `commit.gpgSign=false`, `push.gpgSign=false` y `tag.gpgSign=false`. No activarlos en archivos locales ni ignorar requisitos del remoto. Firmar commits, pushes y etiquetas son operaciones distintas. |
| TLS | http.sslVerify=true; no desactivar para eludir errores de certificados. |
| Credenciales | Únicamente para github.com y gist.github.com, se reinicia la cadena heredada de helpers y se usa el wrapper ~/.local/bin/gh auth git-credential. No se usa un helper global de almacenamiento de texto plano. |
| LFS | Se documenta en la plantilla local, de forma opcional, para evitar imponer un filtro obligatorio en equipos donde git-lfs no está instalado. No eliminar filtros existentes en repositorios LFS. |
| Autocorrección | help.autocorrect=0: no ejecutar comandos corregidos automáticamente. |
| Precedencia | El include privado está al final. Las opciones de repositorio, worktree y línea de comandos pueden tener precedencia adicional. |

## Alias conservados y ampliados

| Alias | Función |
| --- | --- |
| s | Estado corto con rama. |
| sh | Lista de ramas con show-branch. |
| sb | Show-branch con identificadores SHA-1 abreviados. |
| b | Ramas locales/remotas y seguimiento. |
| l | Historial gráfico coloreado, sin estadísticas. |
| lg | Historial gráfico coloreado con estadísticas. |
| ls | Historial compacto con estadísticas cortas. |
| lstat | Variante histórica de l con oneline y stat. |
| lf | Historial con parches y fechas relativas. |
| d | Abre difftool. |
| cm | Commit con mensaje. |
| ca | Commit de cambios rastreados. |
| cam | Commit de cambios rastreados con mensaje. |
| amm | Amend con mensaje. |
| amend | Amend interactivo. |
| ch | Checkout. |
| chb | Crear y cambiar de rama. |
| p | Push verbose con progreso. |

Los alias ca/cam no incorporan archivos nuevos sin git add. Amend reescribe el último commit; no usar sobre historia compartida sin autorización. ch puede cambiar ramas o restaurar rutas: comprobar argumentos. p no concede permiso para publicar ni modifica la política de revisión.

## Instalación controlada (manual)

No ejecutar esta receta sin revisar el estado real de cada ordenador. No se necesita sudo. Antes de cambiar nada:

~~~bash
git --version
command -v nvim
command -v vimdiff
test -x "$HOME/.local/bin/gh"
git config --show-origin --get core.editor
git config --show-origin --get pull.rebase
for clave in commit.gpgSign push.gpgSign tag.gpgSign; do
    git config --show-scope --show-origin --get-all "$clave" || :
done
~~~

El inventario completo de git config puede contener información sensible. Examinarlo localmente, no copiarlo sin depuración a tickets, chats ni repositorios públicos. Revisar también el archivo XDG y las opciones de sistema/repositorio.

1. Comparar .gitconfig con ~/.gitconfig y ~/.config/git/config; conservar los ajustes locales válidos. Si existe ~/.gitconfig, crear una copia de seguridad privada (modo 0600) con nombre único. No sobrescribir ~/.gitconfig.local si ya existe.
2. Preparar ~/.gitconfig.local desde la plantilla y trasladar allí identidad y preferencias locales legítimas, sin exportar contraseñas ni tokens. Usar permisos 0600. Mantener el wrapper y el gestor de secretos ya existentes; la base no instala ni modifica el llavero.
3. Validar sintaxis antes de instalar: git config --file /ruta/al/repositorio/.gitconfig --no-includes --list. La plantilla no contiene identidad activa; verificar la identidad efectiva con git var GIT_AUTHOR_IDENT una vez completada.
4. Si se decide sustituir ~/.gitconfig, copiar de forma explícita la base revisada, conservar su copia anterior y aplicar permisos 0600. Alternativamente, incluir la base desde ~/.gitconfig, teniendo cuidado con las opciones posteriores que puedan anularla. No utilizar enlaces simbólicos sin evaluar qué ocurre al cambiar la rama del repositorio.
5. Comprobar la resolución efectiva de las opciones relevantes con git config --show-origin --get y los alias sobre un repositorio temporal. Probar primero operaciones de solo lectura y un commit de prueba sin publicación. Verificar el helper para GitHub sin imprimir credenciales.
6. Si se usa LFS, comprobar git lfs version y la configuración antes de activarlo. No alterar hooks LFS existentes sin revisión.

### Reconciliar firmas residuales

Después de instalar la versión integrada, repetir las tres consultas de firma desde HOME, desde el repositorio y desde el worktree real de los agentes. El include privado, los condicionales, XDG y otras capas pueden cambiar el resultado. No hay que reordenar el include ni sobrescribir el archivo local: contiene identidad y puede tener otros ajustes válidos. La política no anula exigencias del servidor.

Si una fuente residual autorizada fija `true`, `if-asked` u otro valor activo, resolver su ruta real y el ámbito antes de editar. Hacer una copia privada 0600 del archivo exacto en un directorio 0700, con huella local. No usar la receta en archivos versionados sin revisión ni en una fuente del sistema o del comando no autorizada. En cada fichero de configuración local autorizado, consultar solo la clave activa y sustituirla por `false`; por ejemplo:

~~~
git config --file "$fichero_verificado" --no-includes --get-all "$clave_verificada"
git config --file "$fichero_verificado" --no-includes --replace-all "$clave_verificada" false
~~~

`clave_verificada` será únicamente una de las tres claves de firma arriba listadas. Si los valores ya son falsos o no hay entrada residual, no escribir ni generar otro respaldo. Si hay representaciones activas duplicadas, cotejar el cambio focal y no sustituir otras claves. No mostrar credenciales, editar identidades o claves, ni recuperar o retirar material criptográfico.

Repetir las consultas y confirmar que las tres opciones efectivas son falsas. En repositorio temporal aislado, crear con identidad de prueba un commit vacío sin flags de firma y una etiqueta anotada; comprobar ausencia de firma en ambos objetos, sin publicar nada. No probar un push real. Reversión: si es preciso, restaurar los archivos respaldados por separado después de comprobar que no contienen cambios legítimos posteriores que se perderían, y cotejar nuevamente las fuentes y valores. No reactivar la firma como decisión operativa sin autorización expresa.

La receta no se ha ejecutado en los equipos. Reversión: recuperar la copia privada anterior de ~/.gitconfig y, si se modificó, la copia anterior del archivo local. No eliminar automáticamente configuraciones XDG ni opciones específicas de repositorio.

## Consultas de referencia

- [git-config](https://git-scm.com/docs/git-config): opciones, precedencia, includes.
- [gitcredentials](https://git-scm.com/docs/gitcredentials): helpers.
- [git-pull](https://git-scm.com/docs/git-pull), [git-push](https://git-scm.com/docs/git-push), [git-mergetool](https://git-scm.com/docs/git-mergetool).
- [gh auth git-credential](https://cli.github.com/manual/gh_auth_git-credential).

La política de revisión, ramas, autorizaciones y auditorías de cada proyecto sigue siendo independiente de este archivo. La versión histórica del archivo se conserva en Git.
