#!/bin/sh
case "${1:-}" in
  launch_menu) icon="/usr/share/icons/mate/48x48/categories/applications-system.png"; label='Menú de aplicaciones' ;;
  firefox) icon="/usr/share/icons/hicolor/48x48/apps/firefox.png"; label='Firefox · Wayland' ;;
  brave) icon="/usr/share/icons/hicolor/48x48/apps/brave-browser.png"; label='Brave · Wayland' ;;
  terminal) icon="/usr/share/icons/hicolor/48x48/apps/foot.png"; label='Terminal foot' ;;
  archivos) icon="/usr/share/icons/mate/48x48/apps/system-file-manager.png"; label='Caja · Gestor de archivos' ;;
  tuta) icon="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/512x512/apps/tutanota-desktop.png"; label='Tuta Mail' ;;
  calibre) icon="/usr/share/icons/hicolor/128x128/apps/calibre-gui.png"; label='Calibre · Biblioteca' ;;
  telegram) icon="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/256x256/apps/org.telegram.desktop.png"; label='Telegram' ;;
  captura) icon="/usr/share/icons/mate/48x48/apps/applets-screenshooter.png"; label='Grimshot · Capturar un área' ;;
  *) exit 2 ;;
esac
[ -r "$icon" ] || exit 1
printf '%s\n' "$icon" "$label"
