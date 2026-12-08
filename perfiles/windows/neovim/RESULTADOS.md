# NEOVIM-WIN-001 — Evidencias de la entrega experimental

- Referencia auditada: `14c3a8712ad374a1fd20fa315423667cc7724433`.
- Artefacto oficial: `nvim-win64.zip` 0.12.7, SHA-256
  `c487a2c4fbbe633b62e2c981dbd775c1fd01e11312043d15ca613532565e54ab`, cotejado
  contra el digest de la publicación de Neovim.
- Runtime Windows x64, **Wine 10.0/Xvfb en Linux**: `smoke.lua` devuelve
  `R2WIN SMOKE OK`. Carga inicial del tema, comandos, exrc deshabilitado, rutas
  negativas y 23/23 gramáticas **DLL x64** cargadas con `language.add` y parseo.
- DLL: compilación cruzada LLVM-MinGW 20261202 UCRT con el mismo script/locks del
  perfil, 23 archivos de salida. Los hashes de esta construcción de referencia
  están en `locks/parsers-wine.sha256`. La revisión de TypeScript emitió un
  aviso de retorno en su scanner upstream; no se alteraron las fuentes.
  La verificación Wine no acredita que el compilador Windows nativo produzca
  DLL idénticos ni la compatibilidad con el equipo Windows de destino.
- Linux aislado: `pruebas/verify.lua` original 21 controles, incluidos LSP,
  DAP Python/GDB, Git y Pytest. Controles adicionales `git-entorno.sh`: 3/3;
  `pytest-config/run.sh`: 11/11. No se repitió la batería íntegra de R2 ni se
  cambió un perfil activo. PowerShell 7.7.0 Linux: análisis sintáctico mediante
  `Language.Parser.ParseFile` de los cuatro scripts `.ps1`, sin errores. `Control-gestion.ps1` pasó en
  PowerShell 7 Linux: preparación de opciones HTTPS y no desvío de proxy al
  nivel de configuración; rechazo de versión sin sello/alterada, conservación
  de versión anterior, índice desactivado y rechazo de traversal. Usa datos
  sintéticos y modelo de escritura; no prueba el proxy ni la escritura NTFS.
- PyPI: 30 ruedas descargadas en modo de destino CPython 3.13 x64, sin build ni
  ejecución, contrastadas por nombre y hash con la metadata HTTPS de la
  publicación. No equivale a instalar el entorno en Windows nativo.

## Arranque observado bajo Wine (no HDD del destino)

Neovim x64 0.12.7 con `--headless -i NONE --startuptime`, tres muestras
alternadas por perfil, mismo prefijo Wine y sin vaciar la caché. Tiempo hasta
`NVIM STARTED`, no incluye arranque de Wine:

| Perfil | Muestra 1 | Muestra 2 | Muestra 3 | Mediana |
|---|---:|---:|---:|---:|
| `--clean` | 165,041 ms | 101,351 ms | 95,618 ms | 101,351 ms |
| R2 Windows | 215,834 ms | 212,593 ms | 215,591 ms | 215,591 ms |

No se extrapola memoria, E/S, tiempos fríos ni rendimiento al HDD real.
`Medir.ps1` captura esos valores solo donde Windows permite leerlos; un
contador no disponible queda vacío, no se sustituye por cero.

## Prueba personal pendiente conforme a CP-ED-0012

Carlos realizará personalmente la prueba en Windows. No se requiere VM ni
laboratorio previo; la revisión independiente de código y evidencias no equivale
a la prueba nativa de uso. Quedan pendientes instalación, proxy real, NTFS/ACL,
LSP/DAP, terminal, reversión y rendimiento del HDD. No se autoriza fusión
automática por este checkpoint.

## Subsanaciones focales de PR #4

- CMAKE-ABSENT: el fixture Linux real de CMake/CTest y SQL pasó 8/8.
  `cmake-absent.lua` ejecuta la rama Windows **modelada**: no presenta la
  caché de un nieto sin padre a la guarda, configura desde raíz limpia,
  muestra los tres resultados, normaliza separadores y rechaza el destino
  enlazado sin invocar otra herramienta. El fixture `Integracion.ps1`
  prueba la rama nativa y clang/CTest cuando Carlos la ejecute.
- IMMUTABLE-RUNTIME: después de quitar bytecode solo de un Python aislado
  de prueba, las 7.550 entradas y sus SHA-256 fueron idénticos antes y
  después de CMake/SQL y Pytest. Cuatro scripts PowerShell parseados en
  PowerShell 7 Linux. `Control-gestion.ps1` utiliza el verificador real del
  manifiesto con archivos locales sintéticos: pasa con cambios fuera del
  sello, falla si cambia una fuente o aparece código nuevo en `data`;
  conserva el puntero/la revisión anterior en el modelo, no en NTFS
  real. Se repitió humo Wine con el cambio de Lazy (23/23 gramáticas;
  cachés Lua y de paquetes desactivadas). Las cifras de arranque de la
  tabla son observaciones previas, no una nueva medición nativa.
- PYTEST-HARDLINK: Pytest 9.2.0 en Neovim Linux aislado 14/14, incluidos
  los 11 controles previos y rechazo antes de ejecución de un conftest
  hardlink anidado, rechazo del INI hardlink y exclusión de un test
  hardlink sin perder el test normal. `Sello-Archivos.py` verifica
  metadatos desconocidos y el predicado compartido con un hardlink real
  en Linux. El fixture NTFS no fue ejecutado.
- DOC-CP0012: validación Windows a cargo de Carlos, sin VM; entrega de
  código y evidencias separada de acreditación de uso. No se repitieron
  las otras pruebas ya acreditadas ni se tocó una instalación activa.
