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

## Condiciones antes de fusionar

Falta un entorno de Windows 11 de pruebas autorizado e independiente.
En él: aprovisionar con proxy real autorizado y sin datos privados;
verificar etapa/activación/reversión, DACL y SID, FileId, symlinks/junctions,
revocación, Git/Gitsigns (sin filtros/hooks ni red), Pytest 3.13, los LSP
Python/AutoHotkey/PowerShell y DAP Python, CMake/Ninja, terminal, win32yank y
mediciones específicas. No confundir los fixtures incorporados con resultados
nativos. La instalación en el equipo destino, el merge y el despliegue no
forman parte de esta entrega.
