# 2026-12-03: scheduler, apagado del gNB y PUCCH F2 del Redmi (sin radio)

Otro grupo usaba la B210: todo fue lectura de código de OCUDU `release_26_10` y de logs de la PC de Santi. No se prendió nada.

## Qué se hizo
- **Scheduler de OCUDU** frente a un CSI inválido o un CQI 0: verificado y corregido en el Google Doc y en `PROYECTO.md` (commit `fd29649`).
- **Apagado del gNB** (`investigacion/2026-12-03_apagado-gnb-claude.md`, commit `5f9609c`):
  - el gNB se mata solo a los 5 s del SIGTERM;
  - se traba en la parada de métricas o del control remoto, antes del DU;
  - fueron forzados 5 de 14 apagados el 3/11 y los 7 del escenario iperf.
- **PUCCH F2 del Redmi** (`investigacion/2026-12-03_pucch-f2-redmi-claude.md`):
  - no es potencia: el F1 llega con 9–15 dB y el F2 no se transmite (−4,5 dB es ruido);
  - en n3, los CSI "válidos" son falsas alarmas al azar;
  - el Redmi manda el F2 más seguido con tráfico de subida.
  - Se descarta subir `p0_nominal`; se propone `pucch.sinr_threshold`.
- **Escenario iperf:**
  - la propuesta de escenarios para los docentes ya está presentada (texto en el chat);
  - se escribieron, en la carpeta local fuera de git, `observaciones_guia_santi.md` y `plan_ab_formas_onda.md`.

## Para retomar
- Pruebas del apagado con el perfil `zmq` (sin B210): leer hilos y una corrida sin métricas JSON ni control remoto. Requiere el ok para levantar contenedores.
- Probar `pucch.sinr_threshold` −2 y 0 dB en n3 (requiere el ok para la configuración y para transmitir).
- Comparación A/B/A/B de formas de onda según `Escenario IPERF/plan_ab_formas_onda.md`.
- Corregir en el Google Doc del escenario la frase que propone más potencia o más PRB para el PUCCH.
- Pasarle a Santi las observaciones.
- Revisión de Codex de la investigación del PUCCH.
