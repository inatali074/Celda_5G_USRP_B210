# PUCCH F2 del Redmi: el CSI periódico "solo CSI" no se transmite

Investigación de Claude, 2026-12-03. Corregida el mismo día después de la revisión de `revisiones/2026-12-03_subagente-claude-pucch-f2-redmi.md`.

Fuentes:
- solo lectura de los logs del gNB en la PC de Santi (`~/Descargas/Moviles/5gnacho/logs`);
- código de OCUDU `release_26_10` (`e0db566`).

No se prendió nada.

## Pregunta
En el escenario iperf, en n3, más del 99 % de los PUCCH F2 salen inválidos (`csi1=2222`), con SINR de −4 a −6 dB. Se había propuesto subir `pucch.p0_nominal` o darle más PRB al F2. ¿Es un problema de potencia?

## Los dos tipos de F2
En OCUDU, el CSI periódico va en un recurso F2 propio. Cuando coincide con un HARQ-ACK, se manda junto con el ACK en un F2 del resource set 1 indicado por el PRI (TS 38.213 §9.2.5.2; `pucch_allocator_impl.cpp:1146-1168`). OCUDU configura `simultaneousHARQ-ACK-CSI = true` (`pucch_config.cpp:40`). En el log del PHY, el F2 HARQ+CSI tiene el campo `ack=`.

| Log | Banda | Tipo de F2 | Inválidos | Válidos | SINR media de los válidos |
|---|---|---|---|---|---|
| 2026-11-25 17:54 | n3 | solo CSI | 40 827 | 177 | −4,1 dB |
| | | HARQ+CSI | 1 155 | 3 | −6,3 dB |
| 2026-11-24 19:52 | n78 | solo CSI | 200 576 | 880 | −4,3 dB |
| | | HARQ+CSI | 13 959 | 39 344 | +32,2 dB |

La SINR media de los inválidos es de −4,5 a −4,6 dB en todos los casos.

## Lectura
1. **El Redmi nunca transmite el F2 "solo CSI", en ninguna banda.**
   - −4,5 dB es el piso del estimador del F2 con solo ruido, igual en las dos bandas. El estimador DM-RS con suavizado (`port_channel_estimator_average_impl.cpp:280-294`) deja ruido en la "RSRP". El F1 da −20,6 dB con solo ruido porque usa otro estimador (`pucch_detector_format1.cpp:223-231`), así que **la SINR del F1 y la del F2 no se comparan en número**.
   - Los F2 "solo CSI" válidos son el 0,4 %, todos con SINR baja y bits al azar: son falsas alarmas.
2. **No es falta de potencia.**
   - OCUDU pone todos los ΔF_PUCCH en 0 (`lib/scheduler/config/builder/pucch_config.cpp:14-18`). Para el F2 con 4 bits, 1 PRB y 2 símbolos, Δ_TF ≈ +1,8 dB (TS 38.213 §7.2.1). El F2 no sale con menos potencia por RE que los formatos que sí llegan.
   - En n78 el mismo teléfono manda el F2 HARQ+CSI y llega con +32 dB: o llega fuerte o no llega.
   - Subir `p0_nominal` o los PRB del F2 no cambia un recurso que el UE no transmite.
3. **De dónde salen los CQI reales en n78:** todos vienen del F2 HARQ+CSI, del que se decodifica el 74 %. Por eso hay más CQI cuando hay tráfico: el tráfico de bajada genera ACK que coinciden con la ocasión de CSI. No es que el Redmi "mande el CSI cuando tiene subida", como decía la primera versión.
4. **En n3 no llega ni el F2 HARQ+CSI.**
   - Los 1 158 slots dan 1 155 con `ack=2` (inválido). Esos ACK pasan a DTX y se retransmiten.
   - Los F1 con ACK del mismo teléfono llegan con 14 dB.
   - Hay algo propio de n3 (FDD, 106 PRB a 15 kHz, ubicación de los recursos) que no se identificó.
   - **En n3 el gNB no tiene ningún CQI real:** los "válidos" son falsas alarmas.
5. **Las falsas alarmas son coherentes con el detector.**
   - El CSI part 1 de 4 bits no lleva CRC (TS 38.212 §5.3.3.3 y §6.3.1.2.1).
   - El detector es un GLRT de máxima verosimilitud con métrica 31·m²/(32·‖x‖² − m²) y umbral 14 (`short_block_detector_impl.cpp:136-139, 204-205`).
   - El revisor simuló con solo ruido ≈ 0,6 % de falsas alarmas, con bits uniformes. Lo medido da ≈ 0,4 %.
   - Una falsa alarma actualiza el CQI guardado (`uci_cell_decoder.cpp:248-266`, `ue_cell.cpp:201-210`, `ue_channel_state_manager.cpp:46-53`). Con un CQI 0 se cancelan las retransmisiones.
   - **Consecuencia:** en n3, el "último CQI válido" con el que el scheduler elige el MCS es un valor al azar. Eso explica los saltos de MCS entre 0 y 26.
6. **Causas del lado del gNB descartadas:**
   - **DRX:** está desactivado (`du_high_config.h:136`, `long_cycle = 0`; las configuraciones no lo activan).
   - **Timing advance:** se actualiza con cualquier UCI de más de 0 dB, incluido el F1 (`cell_event_manager.cpp:791-803`).
   - **Control de potencia de lazo cerrado:** el del PUSCH no toca el PUCCH, y el del PUCCH está desactivado (`du_high_config.h:548`).
   - **Ventana de detección:** no hay ninguna que dependa del tráfico.
   - Por qué el Redmi omite el F2 "solo CSI" queda sin explicar. El Motorola (rnti 0x4603) mandó el 99,8 % de sus F2 en la misma celda el 3/11. D-014 (0 PUSCH OK con pedido de CSI aperiódico) es un antecedente del Redmi, pero con otro síntoma.

## Qué se puede hacer (propuesto, sin aplicar; siempre con la B210)
1. **Umbral `cell_cfg.pucch.sinr_threshold`** (−50 a 50 dB, sin valor por defecto). OCUDU trata como no detectado todo PUCCH con menos SINR que el umbral (`uci_indication_selector.cpp:71-79`). No afecta el UCI sobre PUSCH.
   - **Efecto:** con 0 dB se descartan unas 145 de las 180 falsas alarmas de n3; quedan unas 35 entre 0 y 5 dB.
   - **Costo:**
     - se descartan el 5,6 % de los F1 con ACK en n3 y el 7,4 % en n78, que pasan a DTX y se retransmiten;
     - se descartan el 6,8 % de los SR en n3 y el 8,0 % en n78, que suman latencia de subida.
   - **No agrega riesgo de RLF:** los contadores se llevan en la MAC, antes del filtro (`uci_cell_decoder.cpp:183, 266`; `rlf_detector.h:73-85`).
2. **Comparar con la configuración sin CSI** (`gnb_b210_00101_sincsi.yml`). Elimina del todo los CQI al azar, pero también saca el TRS, y eso puede afectar el seguimiento de frecuencia del UE.
3. **Estudiar la adaptación por CQI con el Motorola**, que manda el CSI.
4. **Investigar por qué en n3 no llega el F2 HARQ+CSI.** Por ejemplo, comparar en los logs el PRB y los símbolos de los recursos del set 1 en n3 y en n78.

## Otros datos del código
- `t310 = 1000` ms y `n310 = 1` por defecto (`du_high_config.h:1057` y `:1060`).
- Lazo cerrado del PUCCH: `enable_closed_loop_pw_control = false` (`du_high_config.h:548`), con objetivo de 6 dB para el F2 (`:556`).

## Fuentes externas
- [Análisis de logs de srsRAN CU/DU con srsUE (parte 2)](https://nuradiocncpts.wordpress.com/2025/01/20/srsran-cu-du-and-srsue-control-plane-log-analysis-part-2/): el gNB intenta decodificar un PUCCH F2 de CSI que el UE nunca transmitió, y la SINR baja es la señal de eso.
- [srsRAN_Project, discusión #1088](https://github.com/srsran/srsRAN_Project/discussions/1088): la SINR del PUCCH sale del estimador de canal, y con 1 PRB y 2 símbolos se estima con pocas muestras.
- [srsRAN_Project, issue #449](https://github.com/srsran/srsRAN_Project/issues/449): una falla que aparece con un modelo de UE y no con otros.
- No se encontraron reportes del Redmi ni de UE comerciales que omitan el CSI periódico.
