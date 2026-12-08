# Neovim R2: compatibilidad entre consultas y manejadores Tree-sitter

Las consultas de nvim-treesitter no son autosuficientes: tienen directivas y
predicados que registra el código Lua del mismo plugin. El perfil incorporaba
el directorio de consultas a `runtimepath`, pero la carga gestionada de plugins
no ejecutaba el registro de los handlers. Al interpretar un bloque cercado en
Markdown se reproducía `No handler for set-lang-from-info-string!`.

Cargar directamente el registro fijado tampoco basta: declara `all=false` y
espera un nodo único por captura, mientras que Neovim 0.12.7 y 0.13-dev entregan
listas. Al abrir la misma muestra aparecía `attempt to call method 'range' (a nil
value)`. El adaptador del núcleo común carga el registro del proveedor antes
de exponer sus consultas, y entrega a esos callbacks el último nodo por captura,
igual que hacía [el adaptador de Neovim 0.11.6](https://github.com/neovim/neovim/blob/v0.11.6/runtime/lua/vim/treesitter/query.lua#L790-L851).
No sustituye handlers por funciones vacías, no cambia la API global, no
actualiza las dependencias y no cambia la política de confianza. Conserva la
semántica y las opciones de sustitución del código fijado del proveedor.

## Verificación

`pruebas/treesitter.lua` abre las 23 gramáticas fijadas y compila las consultas
efectivas de cada tipo presente en el runtime. Comprueba el registro de todos
sus predicados y directivas (también los negativos con prefijo `not-`). Con un
buffer sintético real comprueba el resaltador activo de Markdown, la inyección
inline, un bloque Python con identificador en mayúsculas, el alias `ts`, una
etiqueta sin parser y las capturas del código Python. También comprueba las
inyecciones JavaScript y CSS en HTML. La misma regresión se integra en ambos
validadores del paquete. No ejecuta el código presente en los bloques.

- Slimbook, Linux, Neovim 0.13.0-dev instalado, perfil aislado: 23 gramáticas,
  97 consultas, inyecciones y resaltado correctos.
- Binario Windows x64 0.12.7, Wine 10.0 con Xvfb y perfil aislado: mismo resultado.
  No es una prueba bajo Windows 11 nativo.

No se sustituyó el binario ni se modificaron los perfiles activos.
