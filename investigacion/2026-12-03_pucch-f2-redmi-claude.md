# PUCCH F2 del Redmi: el CSI no se transmite (ni por PUCCH ni por PUSCH)

Investigación de Claude, 2026-12-03. Corregida el mismo día después de la revisión de `revisiones/2026-12-03_subagente-claude-pucch-f2-redmi.md`.

> **Segunda corrección (2026-12-03, a la tarde).** Se investigó por qué en n3 no llega el F2 HARQ+CSI (sección final), y la respuesta cambia la lectura de n78.
> - **El error:** los 39 344 F2 "HARQ+CSI válidos, +32 dB" de n78 eran en realidad **F2 con solo HARQ-ACK**. En TDD se juntan más de 2 bits de ACK, así que van en un F2 del set 1, sin CSI. La primera clasificación separaba por el campo `ack=` y no miraba si la línea traía `csi1=`.
> - **Los F2 que sí llevan HARQ+CSI** fallan en n78 igual que en n3.
> - **Conclusión:** el gNB no recibe del Redmi ningún CSI, ni por PUCCH ni dentro del PUSCH, y **ningún CQI del Redmi es real, en ninguna banda**. Revisado por un subagente: `revisiones/2026-12-03_subagente-claude-csi-redmi.md`.
>
> Lo tachado de abajo quedó superado.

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
| 2026-11-24 19:52 | n78 | solo CSI | 200 576 | 880 | −4,7 dB |
| | | HARQ+CSI (con `csi1=`) | 13 959 | 73 | −5,3 dB |
| | | solo HARQ-ACK (sin `csi1=`, varios bits) | 12 | 39 259 | +32,7 dB |

La SINR media de los inválidos es de −4,5 a −4,9 dB en todos los casos.

## Lectura
1. **El Redmi nunca transmite el F2 "solo CSI", en ninguna banda.**
   - −4,5 dB es el piso del estimador del F2 con solo ruido, igual en las dos bandas. El estimador DM-RS con suavizado (`port_channel_estimator_average_impl.cpp:280-294`) deja ruido en la "RSRP". El F1 da −20,6 dB con solo ruido porque usa otro estimador (`pucch_detector_format1.cpp:223-231`), así que **la SINR del F1 y la del F2 no se comparan en número**.
   - Los F2 "solo CSI" válidos son el 0,4 %, todos con SINR baja y bits al azar: son falsas alarmas.
2. **No es falta de potencia.**
   - OCUDU pone todos los ΔF_PUCCH en 0 (`lib/scheduler/config/builder/pucch_config.cpp:14-18`). Para el F2 con 4 bits, 1 PRB y 2 símbolos, Δ_TF ≈ +1,8 dB (TS 38.213 §7.2.1). El F2 no sale con menos potencia por RE que los formatos que sí llegan.
   - En n78 el mismo teléfono manda el F2 HARQ+CSI y llega con +32 dB: o llega fuerte o no llega.
   - Subir `p0_nominal` o los PRB del F2 no cambia un recurso que el UE no transmite.
3. ~~**De dónde salen los CQI reales en n78:** todos vienen del F2 HARQ+CSI, del que se decodifica el 74 %.~~ **Corregido:** ese 74 % eran F2 con solo HARQ-ACK. En n78 tampoco llega ningún CSI real (ver la sección final).
4. **En n3 no llega ni el F2 HARQ+CSI** (en n78 tampoco: ver la sección final).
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
   - ~~**Costo:** se descartan el 5,6 % de los F1 con ACK en n3 y el 7,4 % en n78, y el 6,8 % y el 8,0 % de los SR.~~ **Corregido con la prueba de la B210 (abajo):** esos F1 con ACK por debajo de 0 dB ya eran inválidos (`ack=2`), así que el costo real es casi nulo.
   - **No agrega riesgo de RLF:** los contadores se llevan en la MAC, antes del filtro (`uci_cell_decoder.cpp:183, 266`; `rlf_detector.h:73-85`).
2. **Comparar con la configuración sin CSI** (`gnb_b210_00101_sincsi.yml`). Elimina del todo los CQI al azar, pero también saca el TRS, y eso puede afectar el seguimiento de frecuencia del UE.
3. **Estudiar la adaptación por CQI con el Motorola**, que manda el CSI.
4. ~~**Investigar por qué en n3 no llega el F2 HARQ+CSI.**~~ Hecho: no es propio de n3 (sección final).

## Otros datos del código
- `t310 = 1000` ms y `n310 = 1` por defecto (`du_high_config.h:1057` y `:1060`).
- Lazo cerrado del PUCCH: `enable_closed_loop_pw_control = false` (`du_high_config.h:548`), con objetivo de 6 dB para el F2 (`:556`).

## Fuentes externas
- [Análisis de logs de srsRAN CU/DU con srsUE (parte 2)](https://nuradiocncpts.wordpress.com/2025/01/20/srsran-cu-du-and-srsue-control-plane-log-analysis-part-2/): el gNB intenta decodificar un PUCCH F2 de CSI que el UE nunca transmitió, y la SINR baja es la señal de eso.
- [srsRAN_Project, discusión #1088](https://github.com/srsran/srsRAN_Project/discussions/1088): la SINR del PUCCH sale del estimador de canal, y con 1 PRB y 2 símbolos se estima con pocas muestras.
- [srsRAN_Project, issue #449](https://github.com/srsran/srsRAN_Project/issues/449): una falla que aparece con un modelo de UE y no con otros.
- No se encontraron reportes del Redmi ni de UE comerciales que omitan el CSI periódico.

## Prueba con la B210 (2026-12-03, PC de Santi)
Tres corridas seguidas en n3 con CP-OFDM. Las personas prendieron y apagaron la celda; el Redmi estuvo en el mismo lugar en las tres.

| Corrida | Configuración | Qué cambia |
|---|---|---|
| A | `gnb_b210_00101_n3_cpofdm.yml` | baseline |
| B | `gnb_b210_00101_n3_cpofdm_umbral0.yml` | `pucch.sinr_threshold: 0` |
| C | `gnb_b210_00101_n3_cpofdm_sincsi.yml` | `csi.csi_rs_enabled: false` y `pucch.nof_cell_csi_res: 0` |

Lo de abajo se contó en el log interno de cada corrida (`logs/2026-12-03_140137`, `_140440` y `_140903` en la PC de Santi) y en la consola de métricas. La consola se guardó aparte, porque Docker la borra en el arranque siguiente.

| | A, baseline | B, umbral 0 dB | C, sin CSI |
|---|---|---|---|
| Segundos con el Redmi en la consola | 34 | 70 | 95 |
| F2 solo CSI: inválidos / "válidos" | 1 369 / 5 | 2 350 / 9 | no hay F2 |
| F2 HARQ+CSI: inválidos / válidos | 82 / 0 | 279 / 1 (−3 dB) | no hay F2 |
| Segundos con CQI informado | 5 (CQI 2, 6, 7, 13, 14) | 0 | 0 |
| MCS de bajada (mín–máx, media) | 1–25, 13,0 | 3–11, 7,4 | 1–6, 4,7 |
| NOK de bajada | 25,4 % de 2 386 | 35,3 % de 8 944 | 16,8 % de 2 025 |
| Throughput medio de bajada | 732 kbit/s | 1 085 kbit/s | 113 kbit/s |
| F1 con ACK: ACK / NACK / inválidos (`ack=2`) | 1 767 / 1 / 100 | 5 539 / 6 / 270 | 1 625 / 1 / 59 |
| F1 con ACK por debajo de 0 dB | 101: 100 inválidos y 1 NACK | 272: 270 inválidos y **2 ACK** | 61 |
| SR por debajo de 0 dB | 9 de 266 | 8 de 648 | 22 de 514 |
| Segundos con la subida saturada (`ovl` en la consola) | 6 | 50 | 41 |

En el log del PHY, `ack=2` es el valor que se usa para una carga inválida (`include/ocudu/phy/upper/channel_processors/pucch/formatters.h:296`).

**Lectura:**
1. **El umbral hace lo que se buscaba.**
   - Los F2 "válidos" de B tienen todos SINR menor que 0 dB, así que el scheduler no recibe ninguna falsa alarma.
   - El CQI queda sin valor y el MCS sube de a poco solo con los ACK (OLLA), sin los saltos de 1 a 25 de la baseline.
2. **El costo es casi nulo: 2 ACK buenos de 5 815 y 1,2 % de los SR.**
   - El costo estimado antes (5–8 % de los ACK) estaba mal: contaba F1 que ya eran inválidos.
   - Los F1 que el teléfono manda llegan con unos 12 dB, lejos del umbral.
3. **La configuración sin CSI también elimina los CQI al azar, pero saca el CSI-RS y el TRS.** Con C, el MCS quedó entre 1 y 6.
   - El tráfico de C fue mucho menor (113 kbit/s), así que eso no alcanza para decir que el TRS haga falta.
4. **El NOK de bajada no se puede comparar entre corridas:**
   - la carga fue distinta, y segundo a segundo el NOK sube con la carga (de 4 a 33 % en B);
   - la saturación de la subida (`ovl`) varió;
   - los NACK y los ACK perdidos que registra el PHY no alcanzan para explicar todos los NOK del scheduler, por ejemplo en B: 129 TB descartados por máximo de retransmisiones.

   Queda como limitación.

**Conclusión:** para n3 con el Redmi, `pucch.sinr_threshold: 0` es la opción recomendada. Saca los CQI al azar sin perder ACK y sin tocar el CSI-RS ni el TRS. No mejora la adaptación de enlace en sí: el gNB sigue sin CQI reales en n3 y se apoya solo en los ACK.

## Por qué en n3 no llega el F2 HARQ+CSI (2026-12-03, a la tarde; solo logs, sin prender nada)
**No es propio de n3: tampoco llega en n78.** Se clasificó cada F2 según su contenido: si trae `csi1=`, si trae `ack=` o si trae los dos. Fuentes: los logs internos de la PC de Santi del 24/11, del 3/11 y de hoy.

**1. Recursos.** Los F2 HARQ+CSI usan los mismos recursos del set 1 en las dos bandas:
- PRB 6, símbolos 0–1;
- PRB 44, símbolos 2–3 (n78);
- PRB 99, símbolos 2–3 (n3).

Fallan igual en todos (SINR −5 dB, el piso de ruido), mientras que en esos mismos recursos los F2 con solo HARQ-ACK de n78 llegan con +32,7 dB. No es el PRB ni los símbolos.

**2. Hoy, en n78:** 0 F2 HARQ+CSI decodificados de 10 en la corrida de 13:29 y de 210 en la de 13:42. En la de 13:42, los F2 con solo HARQ llegan bien (652 de 655). En el mismo recurso y un slot después, el F2 con solo HARQ llega con +32 dB y el F2 HARQ+CSI no tiene energía en el DM-RS (`134203`, slots 768.7 y 768.8).

**3. CSI dentro del PUSCH.** Cuando el CSI coincide con un PUSCH, va multiplexado en el PUSCH (`uci_allocator_impl.cpp:297-322`). En el Redmi, **ese PUSCH falla casi siempre**:

| Log | PUSCH con CSI: CRC OK / total | PUSCH sin CSI: CRC OK / total |
|---|---|---|
| n78, 24/11 | 3 / 15 482 (0,02 %) | 129 953 / 197 798 (66 %) |
| n78, hoy (13:42) | 0 / 182 | 2 856 / 3 920 (73 %) |
| n3, hoy, corrida A | 0 / 13 | 556 / 619 (90 %) |
| n3, hoy, corrida B | 0 / 4 | 1 104 / 1 241 (89 %) |

- **Por qué falla todo el PUSCH:** el gNB decodifica el PUSCH suponiendo que una parte de los RE lleva el CSI (rate matching de UCI on PUSCH, TS 38.212 §6.2.7). Si el UE no pone el CSI, el reparto de RE no coincide y falla también el bloque de datos.
- **Es el mismo síntoma que D-014:** con pedido de CSI aperiódico, 0 PUSCH OK.
- **No es el scheduler:** se estratificó por modulación y por SINR en n78 el 24/11. Todos los PUSCH son de primera transmisión (rv=0).

  | Modulación | SINR | PUSCH con CSI: OK | PUSCH sin CSI: OK |
  |---|---|---|---|
  | QPSK | 10–20 dB | 0 de 722 | 97,0 % |
  | 64QAM | 20–30 dB | 0 de 1 416 | 84,1 % |
  | 256QAM | 20–30 dB | 0 de 8 696 | 60,5 % |
  | 256QAM | ≥ 30 dB | 0 de 732 | 93,9 % |

  Los PUSCH con CSI que fallan tienen incluso más SINR media que los PUSCH sin CSI que fallan (22,6 contra 20,4 dB).
- **El β no es la causa:** es semiestático, con índice 9 (`serving_cell_config_factory.cpp:118-126`; `dynamic_beta_offsets = false` en `ue_configuration.cpp:158`).
- **Probable efecto adicional (no probado):** la retransmisión combina con los LLR del primer intento (`pusch_decoder_impl.cpp:126, 327-332`). Después de un KO con CSI, la retransmisión sale OK en el 10,1 % de los casos; después de un KO sin CSI, en el 29 %. Es compatible con un soft buffer contaminado.
- **Los ≈ 200 CSI "válidos" en el PUSCH también son falsos.** Por ejemplo, 64 son `csi1=1011` en ráfagas con el mismo TBS. Cuadra con que el gNB lea bits de datos en esos RE.

**4. Comparación con otros teléfonos** (logs del 3/11, por corrida y por RNTI):
- **Los UE que sí mandan el CSI por F2** (56 a 99,9 % válidos, entre ellos el Motorola) decodifican normalmente el PUSCH con CSI: 91 a 100 % de CRC OK por UE.
- **Los UE con ≈ 0,5 % de F2 válidos** (el Redmi, en varias reconexiones) tienen ≈ 0 % de CRC OK en el PUSCH con CSI (1 de 387 en el mejor caso).

El receptor del gNB funciona, así que la causa está en el UE.

**Conclusión:**
- **El gNB no recibe del Redmi ningún CSI, en ninguna banda.** El Redmi sí transmite bien el F2 con solo HARQ-ACK.
  - **En el PUCCH no hay transmisión:** los F2 solo CSI y HARQ+CSI no tienen energía en el DM-RS.
  - **En el PUSCH, la cantidad de RE de CSI no coincide con la que espera el gNB.** Lo más simple es que el UE no genere el reporte.
  - **No se descarta que mande un CSI part 1 de otro tamaño.** Lo sugieren 3 PUSCH con CSI y CRC OK en n78 (rnti 0x4612), que no deberían existir si nunca lo mandara. Si el UE calculara un CSI mayor que la capacidad del F2, podría descartarlo en el PUCCH (TS 38.213 §9.2.5.2) y mandarlo con otro tamaño en el PUSCH.
  - **Puede que tampoco se pierda el ACK:** que el F2 HARQ+CSI no tenga energía no descarta que el UE mande ese ACK en otro recurso, donde el gNB no escucha.
- **Por eso:**
  - todos los CQI que el gNB tuvo del Redmi son falsas alarmas, también en n78. Entre ellos están los CQI 0 que cortaron la bajada en los casos 3 y 3b;
  - cada PUSCH que coincide con una ocasión de CSI se pierde entero. En n78 el 24/11 fueron 15 482 PUSCH, el 19 % de todos los CRC KO de ese log.
- **Por qué el Redmi no manda el CSI no se identificó:** haría falta el log del módem o su UE Capability.
  - **Hipótesis sin verificar:** con 1 puerto, OCUDU configura `reportQuantity = cri-RI-PMI-CQI` sin `codebookConfig`, que solo agrega con más de un puerto (`lib/scheduler/config/csi_helper.cpp:762-775`). Es una combinación poco habitual, que el módem podría tomar como inválida.
  - **Contraejemplo:** el Motorola sí la acepta.
- **Fuentes externas:** no se encontraron reportes de este comportamiento en srsRAN ni en OCUDU.
  - La lista de UE comerciales probados de srsRAN incluye Redmi Note 10 y 12 5G, pero solo como "funciona".
  - En la [discusión #796](https://github.com/srsran/srsRAN_Project/discussions/796), el F2 se vuelve inválido con un Telit, pero el UE tiene la subida débil, que no es este caso.

**Consecuencia para las configuraciones:**
- **Con el Redmi, la configuración sin CSI** (`gnb_b210_00101_n3_cpofdm_sincsi.yml`, o la equivalente en n78) **también evita perder esos PUSCH**.
- **`pucch.sinr_threshold`** solo filtra el PUCCH: saca las falsas alarmas, pero no evita la pérdida de esos PUSCH.

No se agrega ninguna prueba nueva: queda como conclusión y limitación.
