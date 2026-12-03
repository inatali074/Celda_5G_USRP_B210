# Apagado del gNB: "Could not stop application after 5 seconds. Forcing exit."

Investigación de Claude, 2026-12-03. Código de OCUDU `release_26_10` (`e0db566`), el que corre en la celda.

## Qué pasa (verificado en el código)
- `lib/support/signal_handling.cpp`:
  - al recibir SIGTERM, SIGINT o SIGHUP, el gNB pide un apagado ordenado y arma una alarma de 5 s (`TERMINATION_TIMEOUT_S`);
  - si a los 5 s sigue vivo, imprime el mensaje, vuelca el log ("Emergency flush of the logger") y **se mata a sí mismo con SIGKILL**.
  - Por eso sale con código 137: no lo mata Docker.
- `apps/gnb/gnb.cpp:651-670`, orden de apagado:
  1. `metrics_mngr.stop()`;
  2. el servidor de control remoto;
  3. el DU;
  4. el CU-UP;
  5. el CU-CP;
  6. los gateways SCTP.
- Dos de esos pasos se bloquean esperando a otros hilos:
  - `metrics_manager::stop()` → `stop_event_source::stop()` (`include/ocudu/support/synchronization/stop_event.h:67`) espera que terminen todas las tareas de métricas pendientes. Esas tareas corren en una strand sobre el pool general, que también usa la capa física (`worker_manager.cpp:376`).
  - `remote_server_impl::stop()` (`apps/services/remote_control/remote_server.cpp:225`) espera que se envíen las métricas encoladas al WebSocket, cierra el servidor uWebSockets y hace `join` de su hilo. El panel está conectado a ese WebSocket (puerto 8001).

## Qué muestran los logs
| Fuente | Apagados | Limpios | Forzados |
|---|---|---|---|
| PC de Santi, 2026-11-03 (log interno del gNB) | 14 | 9 | 5 |
| Grabaciones del escenario iperf, 24 y 25/11 (consola) | 7 | 0 | 7 |

- **En los forzados**, el log interno termina en `[GNB] Stopping...` y no aparece nunca `Stopping DU...`. ~~El bloqueo está en los dos primeros pasos (métricas o control remoto), antes de tocar el DU.~~ **Corregido en la prueba 2:** `Stopping DU...` se imprime recién después de parar la radio y la capa física baja, así que su ausencia no ubica el bloqueo antes del DU.
- **En los limpios**, todo el apagado lleva unos 50 ms: DU, F1 Removal, NGReset, E1 Reset, CU-UP, CU-CP y "PCAP files successfully closed".
- **Algunos forzados del 03/11 (16:07, 16:34) fueron antes del commit que agregó el control remoto** (`360e486`, 18:43). El control remoto no puede ser la única causa. ~~El paso común es `metrics_mngr.stop()`.~~ (Ver la prueba 2: el bloqueo está en la parada de la radio.)
- **No hay correlación con los "UL processor is busy"** de los últimos segundos: hay apagados limpios con 137 avisos y forzados con 0.

## Consecuencias
- **Bajas.** El log se vuelca igual, PCAP está desactivado y el USB lo libera el kernel; el siguiente arranque funciona.
- **Se pierden el NGReset y el F1 Removal**, así que el AMF se entera por la caída del SCTP. Los teléfonos se vuelven a registrar.
- `stop.sh` espera 30 s, así que el apagado igual se completa.

## Fuentes externas
- [srsRAN_Project, discusión #935](https://github.com/srsran/srsRAN_Project/discussions/935): el mismo mensaje después de un Ctrl+C, sin respuestas ni causa.
- [srsran-users, marzo de 2024](https://lists.srsran.com/pipermail/srsran-users/2024-March/005514.html): el equivalente en srsUE 4G ("Couldn't stop after 5s"), sin solución.
- Búsqueda del texto exacto en los issues de srsRAN_Project: ningún issue sobre esto. El repositorio está archivado desde junio de 2026.
- Issues de OCUDU en GitLab: la lista no se pudo leer sin sesión.

## Para cerrar la causa (los puntos 1 y 2 se hicieron en la prueba 2)
1. **Capturar el estado de los hilos durante los 5 s** del próximo apagado, solo leyendo: el nombre (`comm`) y `wchan` de cada hilo en `/proc/<pid>/task/*`, desde el host o con `docker exec`. Muestra qué hilo espera a cuál.
2. **Prueba A/B con la misma configuración, una vez sin `metrics.enable_json` ni `remote_control`.** Es un cambio de configuración y requiere el ok del usuario.
3. Con la causa identificada, reportarla en el GitLab de OCUDU.

## Prueba 1 con la B210 (2026-12-03, PC de Santi)
Celda con la opción 1 (`gnb_b210_00101_n78_cpofdm.yml`), métricas JSON y control remoto activos, el panel abierto y dos UE conectados. Se frenó con `stop.sh`. Un vigilante de solo lectura leyó los hilos del gNB cada 0,5 s desde el host.

| Hora (UTC) | Evento |
|---|---|
| 15:20:36,565 | `Stopping...` |
| 15:20:41,490 | `Could not stop application after 5 seconds. Forcing exit.` y "Emergency flush of the logger" |
| 15:20:41 a 15:21:06 | **El proceso sigue vivo**, con sus 18 hilos dormidos (`gnb`, `main_pool#0-4`, `radio`, `lower_phy_*`, `libusb_event`, `uhd_log`, entre otros) |
| 15:21:06,646 | Sale con 137: es el SIGKILL de Docker al vencer `stop -t 30` |

**Hallazgo: el SIGKILL que el gNB se manda a sí mismo no tiene efecto en Docker.**
- El gNB es el PID 1 del contenedor: el entrypoint hace `exec /usr/local/bin/gnb` y `HostConfig.Init` está vacío.
- El PID 1 de un espacio de nombres de PID solo recibe, desde adentro del espacio, las señales para las que instaló un manejador. SIGKILL no puede tener manejador (pid_namespaces(7)), así que `std::raise(SIGKILL)` (`signal_handling.cpp:34`) se ignora.
- **Cada apagado forzado tarda entonces todo el plazo de `docker stop`,** 30 s, y termina con el SIGKILL de Docker (137). Eso explica los 137 del 20/11.

**Dónde se traba:** como en los forzados anteriores, el log interno no pasa de `[GNB] Stopping...`. Tampoco hay ninguna línea más del PHY después de ese momento. La parada no llega al DU, así que se traba en `metrics_mngr.stop()` o en el servidor de control remoto.

No se pudo ver en qué espera cada hilo: sin root, `/proc/<pid>/task/*/wchan` devuelve 0 para un proceso de otro usuario, y el gNB corre como root.

**Arreglo posible (aplicado después, ver abajo):** `init: true` en el servicio `gnb-radio` del compose. Así Docker pone `tini` como PID 1 y el gNB deja de serlo. El SIGKILL del watchdog funcionaría y el apagado forzado terminaría a los ~5 s en lugar de 30 s. No resuelve el bloqueo, solo lo acota.

## Verificación de `init: true` con la B210 (2026-12-03, PC de Santi)
`init: true` quedó en el servicio `gnb-radio` (commit `93bb445`) y se copió a la PC de Santi. Se prendió la celda en n78 (menú 1 de `start.sh`), con un UE conectado.

- **En marcha:** `HostConfig.Init` = `true`. El PID 1 del contenedor es `docker-init` (tini) y `gnb` es su hijo.
- **Apagado** (`docker logs -t` y `State.FinishedAt`, UTC):

| Hora | Evento |
|---|---|
| 16:29:28,005 | `Stopping...` |
| 16:29:32,787 | `Could not stop application after 5 seconds. Forcing exit.` |
| 16:29:32,965 | El contenedor termina, con código 137 |

**Resultado:** el SIGKILL del watchdog ahora mata al gNB. El apagado forzado tardó 4,96 s en lugar de 30 s. El 137 se mantiene: tini termina con 128 + 9 cuando el hijo muere por SIGKILL.

Fue otra vez un apagado forzado, sin `Stopping DU...`. El bloqueo sigue y `init: true` solo lo acota. La causa (`metrics_mngr.stop()` o el control remoto) queda para la prueba 2.

## Prueba 2 con la B210 (2026-12-03, PC de Santi): sin métricas JSON ni control remoto
Configuración `config/gnb/gnb_b210_00101_n78_cpofdm_sinmetricas.yml`: igual a la del menú 1 pero con `remote_control.enabled: false` y `metrics.enable_json: false`. Tres corridas con el Redmi conectado y tráfico, con `init: true`.

| Corrida | `Stopping...` | `Forcing exit` | Fin del contenedor | Resultado |
|---|---|---|---|---|
| 1 | 16:42:04,229 | 16:42:09,061 | 16:42:09,263 | forzado, 137 |
| 2 | 16:51:13,376 | 16:51:18,325 | 16:51:18,480 | forzado, 137 |
| 3 | 16:55:53,179 | 16:55:57,964 | 16:55:58,120 | forzado, 137 |

**Ni las métricas JSON ni el control remoto son necesarios para el bloqueo.**

### Orden real de la parada (corrección)
Después de `metrics_mngr.stop()` y del control remoto (apagado en esta prueba), la parada del O-DU (`apps/units/flexible_o_du/split_helpers/flexible_o_du_impl.cpp:38-43`) sigue este orden:
1. **La radio:** `ru_controller_sdr_impl::stop()` (`lib/ru/sdr/ru_controller_sdr_impl.cpp:82-89`) llama primero a `radio->stop()`. Ese paso detiene los streams de UHD: primero los de transmisión y después los de recepción (`lib/radio/uhd/radio_uhd_impl.cpp:464-475`).
2. **La capa física baja:** después se detiene la capa física baja (`lower_phy_baseband_processor.cpp:63-69`).
3. **El DU:** recién ahí para el DU (`lib/du/o_du_impl.cpp:63-70`), y su parte alta imprime `Stopping DU...` (`lib/du/du_high/o_du_high_impl.cpp:76`).

En los 11 apagados limpios del 3/11, `Stopping DU...` aparece a los 9–13 ms del `Stopping...`.

### Evidencia de los logs
- **En los forzados, el PHY deja de escribir en el instante del `Stopping...`.**
  - En la corrida 1 escribía un PUCCH cada 20 ms y después no hay ni una línea más en 5 s.
  - Pasa lo mismo en los 15 forzados distintos de los logs guardados desde el 20/11: a lo sumo una línea del PHY después del `Stopping...`.
- **Si el bloqueo fuera de las métricas, la radio seguiría andando y el PHY seguiría escribiendo.** Por eso el apagado ya pasó las métricas y llegó a la radio.

### Estado de los hilos (corrida 3)
Se leyó `/proc/<pid>/task/*` con `docker exec` (root dentro del contenedor, sin sudo en el host).
- **Disparo:** el evento `kill` de `docker events`.
- **Muestras:** una de referencia con la celda andando y 12 durante el apagado, cada ~0,45 s.
- **Archivos:** `evidencia/10_apagado/hilos_corrida3_2026-12-03.txt` y el script, `evidencia/10_apagado/vigilar_apagado.sh`.

| Hilo | Antes del apagado | Durante los 5 s |
|---|---|---|
| Principal (el que queda zombi al final, 299/88 ticks) | `hrtimer_nanosleep` (el bucle de 250 ms) | `hrtimer_nanosleep` todo el tiempo, casi sin CPU (+2 ticks en 4 s) |
| Hilo de E/S USB de UHD (`gnb`, `do_poll`) | ≈ 11 % de CPU | **0 ticks**: dejó de mover muestras |
| `lower_phy_tx#0`, `lower_phy_ul#0` | ≈ 27 % y 21 % | siguen igual, ≈ 21 % y 20 % |
| `lower_phy_rx#0` | ≈ 10 % | sube a ≈ 22 % |
| `radio` | ≈ 0,7 % | sube a ≈ 5 % |
| `main_pool#0-4` | ≈ 8 % cada uno | ≈ 6 % cada uno |

**Interpretación:**
- **El hilo principal está en una espera por sondeo de 1 ms.** De los pasos de la parada:
  - `stop_event_source` (métricas) y la espera de la capa física baja (`std::future::wait`) bloquean con futex, y el hilo aparecería en `futex_wait_queue`;
  - la única espera con `sleep_for(1 ms)` es la de `rt_stop_event_source` (`busy_wait_blocker`, `stop_event.h:204`). Es la que usan los streams de UHD en `radio_uhd_tx_stream::stop()` y `radio_uhd_rx_stream::stop()`.
- **El hilo principal está parado en `radio_session_uhd_impl::stop()`,** esperando que se libere un token de un stream de UHD que no se libera.
- **Mientras tanto,** el USB ya no mueve datos y los hilos de la capa física baja siguen girando.
- **Qué token queda tomado no se identificó.** Hace falta la pila de cada hilo: con gdb, o con `/proc/*/stack`, que pide CAP_SYS_ADMIN, y el contenedor no la tiene. Los candidatos son:
  - `transmit()` o `receive()`, que toman el token mientras llaman a UHD;
  - la tarea de `recv_async_msg`, que se vuelve a encolar con el token (`radio_uhd_tx_stream.cpp`).

**Observación sin probar:** el 3/11 fueron forzados 5 de 14 apagados. Desde el 20/11 lo fueron todos los registrados (15 de 15; algunos archivos de log están repetidos y se contaron una vez). Las configuraciones actuales tienen el volcado IQ (hilo `rx_symb_print`), que el 3/11 no estaba. Queda anotado como limitación: no se agrega como prueba.

### Conclusión
- **La traba está en la parada de la radio (UHD), no en las métricas ni en el control remoto.**
- `init: true` la acota a ~5 s.
- **Las consecuencias siguen siendo bajas,** las mismas de arriba: se pierden el NGReset y el F1 Removal.
- **Para reportarla en OCUDU,** alcanzan este documento y la captura de los hilos.
