# Slimbook, fase 6: procedencia de Wi-Fi, BBR3 y APST

Subsanación de atribuciones y prioridades sobre las observaciones de fase 5. Únicamente lecturas locales: no se escaneó Wi-Fi, generó tráfico de prueba, modificó el host, reinició, leyó datos operativos ni cambió el punto de acceso.

## Wi-Fi: separar capacidades, configuración y asociación

| Capa | Lectura |
| --- | --- |
| Driver y radio | AX200 iwlwifi con firmware 77.f39cc7f9.0 cc-a0-77; el PHY anuncia ancho VHT de hasta 160 MHz y capacidades HE en modo managed. `disable_11ac=N`, `disable_11ax=N`, `11n_disable=0`. Nada prueba que el AP o la asociación utilicen un ancho superior. |
| Perfil activo | NetworkManager: banda sin fijar, canal 0, power save default. Drop-in local `wifi.powersave=3` (activar). La interfaz muestra power save ON. Compatible con que NetworkManager aplica el valor por defecto; no prueba que ningún otro actor pueda modificarlo posteriormente. |
| Otros mandos | iwlwifi `power_save=N`, `power_level=0`; iwlmvm `power_scheme=2`. Son parámetros del controlador, no el estado de power save que informa nl80211 para esta interfaz. No es una contradicción. |
| Telemetría vigente | La interfaz sigue en canal 36, 5180 MHz, 20 MHz. En la tabla regulatoria de la interfaz, el canal figura permitido con `no IR` (no iniciar radiación), que no equivale por sí solo a prohibir que un cliente se asocie allí. |

**Atribución:** no se observa un límite explícito de 20 MHz ni desactivación de VHT/HE en las opciones del cliente inspeccionadas. Falta ver la configuración y señalización del AP y las condiciones contemporáneas; 20 MHz podría obedecer a reglas regulatorias, política de canal/ancho del AP, coexistencia o negociación. No inferir que el ahorro causó el ancho ni que 160 MHz sea preferible. Primero, cotejar **lectura** del ancho anunciado por el AP administrado o con el responsable autorizado, sin autenticarse, escanear ni capturar remotamente sin permiso. Si el AP ya anuncia 20 MHz, no tiene sentido experimentar cambiando el cliente para solucionar ese ancho.

## BBR3: valor de origen y ámbito

Liquorix lleva `CONFIG_TCP_CONG_BBR3=y` y `CONFIG_DEFAULT_TCP_CONG="bbr3"`; es el valor activo de `tcp_congestion_control`. No se localizó override en los ficheros sysctl estándar leídos; no se ha excluido programación por socket o una ruta de configuración no inspeccionada. Permitidos al usuario: `reno bbr3`; CUBIC aparecía disponible en fase 1, pero no está permitida su selección por un proceso sin privilegios bajo este valor, de modo que no se ha ejecutado un A/B BBR3/CUBIC. No ampliar la lista para conseguir un ensayo. `fq_codel` sigue siendo el default global y la radio expone `noqueue`; no inferir que el flujo real atraviesa FQ-CoDel o que las colas del driver y del AP estén vacías. BBR3 es del emisor TCP, no explica por sí solo velocidad negociada ni toda la latencia o la descarga. No cambiar buffers, qdisc ni algoritmo global para poner a prueba la radio.

## NVMe: APST cero es una selección de arranque, no una incapacidad probada

`nvme_core.default_ps_max_latency_us=0` está expresamente definido en la fuente de GRUB y se vio en la línea efectiva. La lectura del módulo es 0, `force_apst=N`, y los dos controladores exponen 0 µs en su archivo PM QoS de tolerancia. La política: un máximo APST de cero apaga APST en el driver Linux; no equivale a deshabilitar toda gestión PCIe o todo ahorro de la controladora. No se consultaron Identify/Get Features, SMART ni administraciones de controladora; falta comprobar por vía autorizada la tabla de estados y restricciones particulares. Se desconoce la motivación del ajuste local anterior; no se deduce que exista una regresión de latencias o cuelgues históricos.

## Orden futuro y barreras

1. **Separar causas sin cambios.** Cotejar ancho anunciado por AP, regulatorio, ancho asociado y situación física en un intervalo comparable. Recuperar el motivo documentado de APST=0 si existe. Ante reinicios autorizados, comprobar qué ajustes permanecen efectivos en B; ambos kernels pueden heredar el argumento de GRUB y eso impediría evaluar APST aunque cambie el kernel.
2. **Wi-Fi solo tras ventana y autorización independientes.** Medir RTT p95/p99 y reintentos puntuales en un par aprobado, sin tocar el ancho ni router. A/B solo power save cliente si aún hay efecto medible y mismo AP/canal/RSSI. Registrar baseline y acto de restaurar, comprobar asociación y minimizar tráfico. Comparar ancho/canal sería otro experimento y no está autorizado.
3. **TCP sólo si el problema se atribuye al flujo y red.** Medir sender/receiver y dirección efectiva. Contra un par de laboratorio y volumen acotado, selector por conexión de un algoritmo ya permitido, no símbolo simplemente disponible. No usar Reno como sustituto de CUBIC en un informe. Cualquier ensayo CUBIC que requiera ajuste de permisos queda pendiente.
4. **APST solo tras consentimiento específico.** Verificar primero estados, quirks, errores y recuperación por medios autorizados; no manipular parámetros de arranque en esta fase. Si se autoriza más adelante un ensayo con límites soportados, estimar consumo en reposo y latencia de primera I/O después del periodo de reposo sobre archivos sintéticos, no volumen de producción. Abortar ante timeout, reset o pérdida de estabilidad, volver al valor previo y verificar integridad. APST y runtime PM PCI se prueban independientemente.

### Fuentes

- [NetworkManager: 802-11-wireless.powersave](https://networkmanager.dev/docs/api/latest/settings-802-11-wireless.html) y [NetworkManager.conf: defaults por conexión](https://networkmanager.dev/docs/api/latest/NetworkManager.conf.html).
- [Linux Wireless, iwlwifi](https://wireless.docs.kernel.org/en/latest/en/users/drivers/iwlwifi.html).
- [Linux ip-sysctl: TCP congestion control](https://docs.kernel.org/networking/ip-sysctl.html), [Google BBR](https://github.com/google/bbr).
- [Código fuente nvme_configure_apst](https://kernel.googlesource.com/pub/scm/linux/kernel/git/torvalds/linux/+/55b53566aca7ffffa2b0447ffc02e6b1dabca634/drivers/nvme/host/core.c), [Linux gestión PCI de energía](https://docs.kernel.org/power/pci.html).

## Comprobaciones adicionales y actualización de prioridades

- El [commit de configuración Liquorix 43d4497](https://github.com/damentz/liquorix-package/commit/43d4497b27d8da474653c6483e89c7711750c648) seleccionó BBR3 en lugar del símbolo BBR anterior. Esto acredita la selección del empaquetado, no el identificador de cada parche de origen en el binario. En la vista local de `ss -tin state established` se identificaron 37 sockets reportando BBR3; solo se conservó el agregado. El ámbito de esa vista y una muestra puntual no representan todos los sockets del host ni lo elegido por un servidor remoto. BBR usa un modelo de entrega y RTT con pacing; [CUBIC](https://www.rfc-editor.org/rfc/rfc9438.html) emplea una evolución cúbica de ventana frente a congestión. No son resultados de un A/B local. Se observó `tcp_limit_output_bytes=4194304`: límite de datos en cola por socket configurado para TCP Small Queues, no tamaño efectivo de las colas de radio ni retardo. Las métricas de pacing, RTT, retransmisión, entrega y dirección del emisor deben tomarse del flujo de laboratorio, no de tráfico ajeno.
- Los dos NVMe estaban live, firmwares Samsung 2B4QFXO7 y WD 234140WD; dos sensores NVMe reportaron 26,85 y 30,85 °C sin carga inducida. No se asignan las temperaturas a un modelo sin cotejar su enlace sysfs. El dispositivo de administración no era legible desde este ejecutor. HMB anunciado, energías y estados efectivos requieren Identify/Get Features autorizado; la inspección previa de firmware, políticas APST y estado térmico no sustituye SMART ni acredita su salud.

| ID de matriz | Capacidad y valor efectivo | Problema/hipótesis y prioridad | Prueba, criterio y reversión |
|---|---|---|---|
| SL-NET-01 | AX200 anuncia capacidades VHT/HE, asociación de 20 MHz | No se acredita cuello ni causa. Prioridad: atribuir ancho sin cambios | Cotejar primero AP y asociación. No proponer 80/160 MHz por defecto; no modificar router, regulatorio o seguridad. |
| SL-NET-02 | NetworkManager activa ahorro; visible por nl80211 en conexión | Si aparecen colas de RTT con CA, posible latencia ligada al despertar; pendiente | Tras autorización específica, A/B de sólo ahorro, cinco pares, RSSI/canal comparables. Preferir cambio si p95 cae ≥10% sin degradar caudal más de 5% y sin desconexiones; volver exactamente al estado observado y verificar. |
| SL-TCP-01 | BBR3 observado global y por 37 sockets; CUBIC no seleccionable por usuario en esa política | Sin evidencia para sustituir BBR3 ni combinar cambios de qdisc/búfer | Evaluar conexiones de laboratorio, primero mantener BBR3 y medir dirección/carga. No tocar permisos, qdisc ni algoritmo global. |
| SL-IO-01 | APST=0 explícito, estados/HMB sin acreditar; NVMe disponibles | Posible ahorro frente a latencia de despertar; sin antecedentes explicados, no activar | Autorizar lectura y prueba por dispositivo antes de cualquier A/B. Exigir cero resets/errores, latencia aceptable, persistencia intacta y retorno al valor previo. Un arranque con otro kernel no aísla APST. |
