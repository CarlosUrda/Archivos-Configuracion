# Archivos-Configuracion — Neovim Lenovo R2: subsanaciones de la PR #3

[Dictamen independiente](https://github.com/CarlosUrda/Archivos-Configuracion/pull/3#issuecomment-7523543924) sobre el HEAD inicial `19e49679d942a29450314d98845b2d5610a1cff0`.

### ED-PR3-NEO004-ENV-GIT

Todas las órdenes Git a cargo del instalador pasan por el ejecutable de sistema con una lista positiva de entorno. No se heredan selectores de directorio, worktree, índice, objetos, plantillas, config o namespace. Los repositorios de plugins se crean de forma exclusiva y se verifica su identidad antes de escribir el remoto y después del checkout. No hay transporte local, SSH ni configuración Git de usuario; HTTPS, verificación TLS y revisión fija. Se neutralizan además las opciones heredadas conocidas de npm, pip y herramientas de instalación; npm acepta solo las dependencias HTTPS del registro con integridad del lock y no ejecuta scripts. Estas medidas no son un sandbox para un entorno de terminal deliberadamente hostil.

Tres comprobaciones dirigidas en Git 2.43.0: dos repositorios nuevos reciben correctamente su remoto con variables adversas; la configuración, el índice, los objetos y el archivo de control del repositorio separado conservan sus huellas; un destino existente o un nombre que salga del perfil se rechazan. La prueba no usa red ni ejecuta la secuencia defectuosa. Cotejada también una consulta HTTPS pública de solo lectura con el entorno restringido, sin descargar ni instalar plugins.

### ED-PR3-NEO003-PYTEST-CONFIG

En Pytest 9.2.0, la función de descubrimiento de configuración seleccionó el fichero del padre pese al `rootdir` hijo, sin ejecutar esa configuración ni sus pruebas. `:TestProject` ahora fija `-c`: fichero inmediato regular y validado o configuración vacía `/dev/null`. Impide que el entorno Python/Pytest heredado o la búsqueda ascendente seleccionen otra configuración o plugins automáticos. Conserva plugins locales solicitados de forma expresa y configuraciones propias admitidas por Pytest. La confianza es sobre el código del proyecto y no limita arbitrariamente lo que puedan hacer pruebas y plugins expresamente autorizados.

Ocho comprobaciones con el lock: aislamiento del padre y variables heredadas, precedencia y configuración local positiva (TOML, INI, pyproject y tox), conftest y plugin expresos, y rechazo de enlaces a una configuración o conftest ajenos. El caso del worktree se conserva en las regresiones de integración.

### Reproducción y custodia

Ejecutar las regresiones descritas en `INSTALACION.md` con los binarios y dependencias ya preparados en un perfil aislado. Este delta no requirió instalar nada, no cambió el binario ni el perfil activo y no modifica las conclusiones de la instalación limpia de R2. La comparación del respaldo privado no publica sus archivos, hashes individuales ni rutas privadas. La rama del Lua histórico y la PR #2 no se modifican.

Con Git 2.43.0, Pytest 9.2.0 y el Neovim 0.13-dev ya instalado, se repitió la suite sobre la configuración candidata y las dependencias aisladas ya verificadas: **56 controles favorables** (45 previos, 3 de Git y 8 de Pytest); ejecución con código 0 y `:checkhealth` completado. Un ensayo intermedio concurrente alcanzó el límite de diez segundos al iniciar CMake LSP. Se amplió el margen de espera únicamente en el arnés y se cerraron sus servidores de prueba antes del bloque de depuración; el ensayo final secuencial inicializó CMake y verificó Python/DAP y GDB. GDB emitió el aviso conocido notStopped para puntos de excepción, sin impedir las paradas de línea y el paso verificados. Se conservan las limitaciones de GDB y la comprobación SSH pendiente de R2. No se repitió la instalación desde red por la restricción expresa de no instalar: se comprobaron por separado la fase Git (sin escrituras fuera del destino) y los controles funcionales con las dependencias preparadas.

La salida sintética, con rutas locales anonimizadas, está en `verificacion-subsanaciones-pr3.txt`. El manifiesto de distribución queda actualizado.

### ED-PR3-NEO003-PYTEST-CONFTEST-NESTED

[Reauditoría parcial](https://github.com/CarlosUrda/Archivos-Configuracion/pull/3#issuecomment-7524171414), HEAD anterior `2ed71fd7a907c2053350066fa3e9959636799495`. El hallazgo Git quedó cerrado y no se modifica su implementación.

El código de Pytest **9.2.0** confirma el hallazgo: `--ignore` filtra nodos de colección, mientras que `_loadconftestmodules` usa un recorrido aparte, con `is_file()` antes de importar. También existe precarga de los directorios inmediatos `test*`. El contraste de la versión bloqueada se hizo por inspección; no se ejecutó el cargador sin corregir contra un archivo externo.

El adaptador se instala antes de la precarga y permanece durante la colección. Reutiliza las exclusiones canónicas del proyecto, comprueba los directorios y valida inmediatamente antes de importar que el archivo es regular, no es un enlace y pertenece a la raíz autorizada. Los archivos regulares de subdirectorios admitidos conservan sus fixtures. La dependencia de los dos métodos internos está limitada a Pytest 9.2.0 y falla en cerrado con otras versiones. La confianza explícita y los límites frente a código autorizado y cambios concurrentes hostiles no cambian.

Regresiones por `:TestProject`: (1) uso de fixture legítimo a dos niveles; (2) el conftest enlazado con destino externo es rechazado con diagnóstico explícito y proceso no exitoso; (3) ni un proyecto hijo ni un directorio enlazado con nombre `test*` se precargan o recopilan, comprobado desde un test legítimo. Se mantienen los ocho controles originales de Pytest y los componentes restantes del perfil. Véase `verificacion-pytest-conftest.txt`. No se instaló nada ni se cambió el binario o el perfil activo.

Verificación del candidato en el Lenovo, sin instalar: los **11 controles dirigidos** (ocho previos y tres nuevos) y los demás bloques de regresión volvieron a pasar. El lanzador completo llegó al ensayo de portapapeles, donde el Sway de prueba no pudo alojar su socket UNIX por longitud de ruta. Se repitió solo ese ensayo con un directorio temporal corto y pasó. `:checkhealth` se ejecutó por separado en el mismo perfil de ensayo. No se repitió la descarga o instalación de dependencias ni se tocaron Sway o Waybar activos.
