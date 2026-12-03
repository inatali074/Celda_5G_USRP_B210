# Revisión de `investigacion/2026-12-03_pucch-f2-redmi-claude.md`

Revisor: subagente de Claude, en solo lectura (Codex no estaba disponible: se terminó el plan). Es el mismo modelo que hizo la investigación, así que no cuenta como revisión de otra IA. El subagente verificó el código de OCUDU `e0db566` y las configuraciones de n3 y n78. No tuvo acceso a los logs: los números de las tablas no los verificó.

## Hallazgos
1. **Citas de código (baja).** Todas existen y dicen lo que afirma el documento.
   - Faltan líneas: `enable_closed_loop_pw_control` está en `du_high_config.h:548` y `pucch_f2_sinr_target_dB` en `:556`.
   - El nombre YAML es `cell_cfg.pucch.sinr_threshold`. El rango va de −50 a 50 y no tiene valor por defecto.
   - El umbral se aplica a F0/F1 y a F2/F3/F4, pero no al UCI sobre PUSCH.
2. **Lógica central.**
   - **2a (media).** La SINR de F1 y la de F2 salen de estimadores distintos:
     - F1: `pucch_detector_format1.cpp:223-231`;
     - F2: estimador DM-RS con suavizado, `port_channel_estimator_average_impl.cpp:280-294`.

     Por eso no se pueden comparar en número. Con solo ruido, el F1 da −20,6 dB y el F2 −4,5 dB. Los argumentos válidos son tres:
     - el piso de ruido del estimador del F2;
     - la bimodalidad;
     - la potencia por RE: ΔF_PUCCH = 0 en OCUDU (`pucch_config.cpp:14-18`) y Δ_TF del F2 ≈ +1,8 dB (4 bits, 1 PRB, 2 símbolos; TS 38.213 §7.2.1).
   - **2b (media).** En n3 no hay ni un F2 real. No se puede extrapolar lo de n78 ni descartar una causa propia de la banda.
   - **2c (alta).** No se separan los F2 "solo CSI" de los F2 "HARQ+CSI". Cuando el CSI coincide con un HARQ-ACK, OCUDU usa un recurso del set 1 (`pucch_allocator_impl.cpp:1146-1168`, TS 38.213 §9.2.5.2; `simultaneousHARQ-ACK-CSI = true`, `pucch_config.cpp:40`). Eso podría explicar la dependencia con el tráfico.
   - **2d (media).** Cuando hay PUSCH en el slot, el CSI va en el PUSCH y no se programa el F2 (`uci_allocator_impl.cpp:297-322`). Hay que aclarar el denominador del caso de 200 o más PUSCH/s.
   - **2e (media).** D-014 (0 PUSCH OK con pedido de CSI) es otro síntoma y no prueba lo mismo.
3. **Falsas alarmas (baja): son coherentes.**
   - El detector es un GLRT de máxima verosimilitud con métrica 31·m²/(32·‖x‖² − m²) y umbral 14 (`short_block_detector_impl.cpp:136-139, 204-205`).
   - Con LLR de solo ruido, la simulación da ≈ 0,6 % de falsas alarmas, con bits uniformes.
   - Conviene citar también TS 38.212 §6.3.1.2.1.
   - El 0,6 % sin PUSCH en n78 coincide con el piso de falsas alarmas.
4. **Alternativas del lado del gNB (baja).**
   - El TA se actualiza con cualquier UCI de más de 0 dB, incluido el F1 (`cell_event_manager.cpp:791-803`).
   - El lazo cerrado del PUSCH no toca el PUCCH.
   - No hay una ventana de detección que dependa del tráfico.
   - Queda por descartar la explicación de 2c.
5. **`sinr_threshold` (media).**
   - No agrega riesgo de RLF: los contadores se llevan en la MAC, antes del filtro (`uci_cell_decoder.cpp:183, 266`; `rlf_detector.h:73-85`).
   - Los ACK descartados pasan a DTX y se retransmiten.
   - Hay que dar el porcentaje de SR por debajo del umbral.
   - Con 0 dB quedan unas 35 de 180 falsas alarmas.
   - Conviene compararlo con la configuración sin CSI (`gnb_b210_00101_sincsi.yml`), que también quita el TRS.

## Integración (Claude, 2026-12-03)
Se separaron los F2 por el campo `ack=` en los logs de la PC de Santi:

| Log | Tipo de F2 | Inválidos | Válidos | SINR de los válidos |
|---|---|---|---|---|
| n3, 2026-11-25 17:54 | solo CSI | 40 827 | 177 | −4,1 dB |
| n3 | HARQ+CSI | 1 155 | 3 | −6,3 dB |
| n78, 2026-11-24 19:52 | solo CSI | 200 576 | 880 | −4,3 dB |
| n78 | HARQ+CSI | 13 959 | 39 344 | +32,2 dB |

El hallazgo 2c se confirma y cambia la conclusión:
- **El Redmi nunca manda el F2 "solo CSI", en ninguna de las dos bandas.** Los válidos son falsas alarmas (≈ 0,4 %).
- **En n78 sí manda el F2 HARQ+CSI**, con un 74 % decodificado. De ahí salen todos los CQI reales, y por eso hay más CQI cuando hay tráfico.
- **En n3 no llega ni el F2 HARQ+CSI.** En esos 1 158 slots se pierden también los ACK: 1 155 tienen `ack=2`, así que pasan a DTX y se retransmiten.

Por otro lado, el 6,8 % de los SR en n3 y el 8,0 % en n78 tienen SINR menor que 0 dB.

El documento se corrigió con todo esto.
