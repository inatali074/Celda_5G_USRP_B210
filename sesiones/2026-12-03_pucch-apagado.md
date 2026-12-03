# 2026-12-03: scheduler, apagado del gNB y PUCCH F2 del Redmi

A la mañana otro grupo usaba la B210, y el trabajo fue leer el código de OCUDU `release_26_10` y los logs de la PC de Santi. A la tarde se hicieron las pruebas del apagado con la B210 en la PC de Santi; la celda la prendieron y la apagaron las personas.

## Qué se hizo
- **Scheduler de OCUDU** frente a un CSI inválido o un CQI 0: verificado y corregido en el Google Doc y en `PROYECTO.md` (commit `fd29649`).
- **Apagado del gNB** (`investigacion/2026-12-03_apagado-gnb-claude.md`, commit `5f9609c`):
  - el gNB se mata solo a los 5 s del SIGTERM;
  - se traba en la parada de métricas o del control remoto, antes del DU;
  - fueron forzados 5 de 14 apagados el 3/11 y los 7 del escenario iperf.
  - prueba 1 con la B210: el SIGKILL del watchdog no tenía efecto porque el gNB era el PID 1 del contenedor, y cada apagado forzado esperaba los 30 s de `docker stop`;
  - arreglo `init: true` en `gnb-radio` (commit `93bb445`), copiado a la PC de Santi y verificado con la B210: el apagado forzado terminó a los 4,96 s.
  - prueba 2 con la B210 (`gnb_b210_00101_n78_cpofdm_sinmetricas.yml`, 3 corridas): las 3 forzadas;
  - con la captura de los hilos (`evidencia/10_apagado/`) se corrigió la conclusión: la traba está en la parada de los streams de UHD, no en las métricas ni en el control remoto.
- **PUCCH F2 del Redmi** (`investigacion/2026-12-03_pucch-f2-redmi-claude.md`), revisada por un subagente de Claude porque Codex no estaba disponible (`revisiones/2026-12-03_subagente-claude-pucch-f2-redmi.md`):
  - el Redmi nunca manda el F2 "solo CSI"; en n78 los CQI vienen del F2 HARQ+CSI (74 %);
  - en n3 no llega ni el F2 HARQ+CSI, y los CSI "válidos" son falsas alarmas al azar;
  - no es potencia: se descarta subir `p0_nominal`.
  - a la tarde, al investigar por qué en n3 no llega el F2 HARQ+CSI, apareció un error de clasificación:
    - el 74 % de n78 eran F2 con solo HARQ-ACK;
    - el Redmi no manda el CSI ni por PUCCH ni por PUSCH, en ninguna banda;
    - el PUSCH con CSI multiplexado se pierde entero.
  - probado con la B210 en n3 (A baseline, B `sinr_threshold: 0`, C sin CSI): el umbral elimina los CQI al azar y cuesta 2 ACK de 5 815 y el 1,2 % de los SR. Se recomienda `gnb_b210_00101_n3_cpofdm_umbral0.yml`.
  - La primera versión comparaba la SINR del F1 con la del F2 (estimadores distintos) y atribuía el CSI al tráfico de subida; quedó corregida.
- **Escenario iperf:** las observaciones a la guía de Santi se le pasaron (2026-12-03).
  - la propuesta de escenarios para los docentes ya está presentada (texto en el chat);
  - se escribieron, en la carpeta local fuera de git, `observaciones_guia_santi.md` y `plan_ab_formas_onda.md`.

## Para retomar
- Nada pendiente del escenario iperf. La comparación A/B de formas de onda se descartó por decisión del usuario (2026-12-03): la diferencia queda como cualitativa y la limitación está en el Google Doc.
- **Descartado por el usuario (2026-12-03):** medir la calidad de la llamada SIP, probar `zeroCorrelationZoneConfig`, P-003 y llevar el IMS del Redmi al informe.
- **Informe final:** lo editan los compañeros en el Drive. Se leyó entero y se le pasó al usuario la lista de correcciones (CSI del Redmi, DFT-s-OFDM con el ensayo iperf, throughput de n3 ya medido, explicación del PUCCH y +57 % en la pestaña iperf, y detalles menores).
- Cerrado el pendiente del 20/11 sobre el código 137 al frenar.
