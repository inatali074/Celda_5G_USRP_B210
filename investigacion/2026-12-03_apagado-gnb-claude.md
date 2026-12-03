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

- **En los forzados**, el log interno termina en `[GNB] Stopping...` y no aparece nunca `Stopping DU...`. El bloqueo está en los dos primeros pasos (métricas o control remoto), antes de tocar el DU.
- **En los limpios**, todo el apagado lleva unos 50 ms: DU, F1 Removal, NGReset, E1 Reset, CU-UP, CU-CP y "PCAP files successfully closed".
- **Algunos forzados del 03/11 (16:07, 16:34) fueron antes del commit que agregó el control remoto** (`360e486`, 18:43). El control remoto no puede ser la única causa. El paso común es `metrics_mngr.stop()`.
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

## Para cerrar la causa (propuesto, sin hacer)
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
