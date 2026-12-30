# Archivos de Configuración
Archivos de Configuración de distintas herramientas usadas: Vim, Git, Bash, etc.

## Documentación actual

- [Configuración común de Git](.gitconfig) y [guía de instalación y alias](GUIA-GIT.md).
- [Plantilla local de Git](gitconfig.local.example): identidad, firma y opciones de cada equipo, sin secretos.
- [Guía de Vim y Neovim](GUIA-VIM.md): manual organizado y ampliado.
- [Chuleta de vi original](chuleta-vi.txt): referencia histórica conservada.
- [Perfil de escritorio Lenovo: Sway y Waybar](perfiles/lenovo/README.md): configuración documentada y separada de los archivos históricos.
- [Hoja de ruta de investigación Linux para agentes](perfiles/linux/HOJA-DE-RUTA-LINUX-AGENTES.md): objetivos, telemetría y puertas de aceptación de Optimización de Equipos.

Repositorio público de herramientas y entornos de desarrollo: las configuraciones compartidas deben ser genéricas y no incluir información privada ni credenciales. Los perfiles se adaptan y prueban antes de instalarse. El archivo histórico `sway/config` conserva órdenes de terminación de procesos que requieren revisión; utilizar el perfil documentado como referencia actual.

La configuración Git común no debe instalarse sin contrastar primero los ajustes locales. Las indicaciones de plugins que siguen son históricas; no se han revalidado en esta revisión.

## Notas históricas de instalación

Los archivos se pueden distribuir opcionalmente de la siguiente manera:

_~/.bashrc_

_~/.bash_profile_

_~/.gitconfig_

_~/git-completion.bash_

_~/git-prompt.sh_

_~/.vim/vimrc_

Para poder usar el gestor de plugins Vundle hay que instalarlo previamente mediante:

`$ git clone https://github.com/VundleVim/Vundle.vim.git ~/.vim/bundle/Vundle.vim`

Una vez instalado el plugin Vundle, dentro de vim ejecutar el comando :PluginInstall! Parara instalar y actualizar todos los plugins configurados en vimrc.

En https://github.com/Valloric/YouCompleteMe se encuentran la información para la instalación del plugin YouCompleteMe.
Para poder usar este plugin, primero se debe añadir en vimrc la línea 'valloric/youcompleteme', actualizar Vundle y después ir a la carpeta ~/.vim/bundle/youcompleteme y compilarlo el plugin ejecutando ./install.py --clang-completer. 
Este plugin se debe instalar solo con la opción --clang-completer para evitar la parte que corresponde a JavaScript. Si se desea incluir la parte de JavaScript se debe ejecutar ./install.py --all, añadir en vimrc la línea del plugin 'marijnh/tern_for_vim' y luego ejecutar cd ~/.vim/bundle/term_for_vim && npm install (http://ternjs.net/).
Además, para que funcione correctamente este plugin tern_for_vim en ubuntu, se debe realizar el siguiente cambio:

Ubuntu "node.js" command is "nodejs" not "node". It works by modify autolad/tern.vim line 15 from
let g:tern#command = ["node", expand(':h') . '/../node_modules/tern/bin/tern', '--no-port-file']
to
let g:tern#command = ["nodejs", expand(':h') . '/../node_modules/tern/bin/tern', '--no-port-file'].
Can you add a option to set node.js command?
eg: let tern_nodejs_cmd = "nodejs"


Fuente de donde obtener plugins para vim:
http://vimawesome.com/

Fuente de donde se han obtenido los datos de instalación de plugins para javascript: http://oli.me.uk/2013/06/29/equipping-vim-for-javascript/

## Ámbito del repositorio

Este repositorio recoge la configuración general, mantenimiento y optimización de los equipos y sus herramientas, con independencia de cualquier proyecto concreto. Es la base documental de la misión prioritaria de Optimización de Equipos: optimizar los equipos de Æternitatis y su funcionamiento conjunto, conforme a la [misión y hoja de ruta de OE](perfiles/linux/HOJA-DE-RUTA-LINUX-AGENTES.md#objetivo-y-límites). Las aplicaciones transversales no sustituyen esa misión ni las competencias funcionales de otros proyectos. Incluye scripts, mediciones y estudios de rendimiento general. La configuración específica de infraestructura, usuarios, agentes y servicios de un proyecto corresponde al repositorio propio de ese proyecto.

Criterio de separación: si una configuración conserva su utilidad aunque el proyecto que motivó el cambio deje de existir, corresponde a este repositorio. Separar los cambios mixtos según su finalidad. No publicar información privada, credenciales ni detalles internos de proyectos.
