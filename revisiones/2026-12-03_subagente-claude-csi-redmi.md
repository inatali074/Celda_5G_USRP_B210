# Revisión de la segunda corrección del PUCCH F2 del Redmi

Qué se revisó:
- en `investigacion/2026-12-03_pucch-f2-redmi-claude.md`, la "Segunda corrección" y la sección "Por qué en n3 no llega el F2 HARQ+CSI";
- en `PROYECTO.md`, el párrafo del PUCCH (línea ~200).

Cómo se revisó:
- **Revisor:** un subagente de Claude, en solo lectura. Codex no está disponible. Es el mismo modelo que hizo la investigación, así que no cuenta como revisión de otra IA.
- **Logs:** el revisor recontó los números en copias locales de los logs del 24/11, del 3/11 y de hoy.
- **Código:** verificó el código de OCUDU `e0db566`.

## Veredicto
- **Números:** los centrales coinciden. La reclasificación de n78 es correcta: los 39 259 F2 a +32,7 dB son F2 con solo HARQ-ACK, de 3 o 4 bits y sin `csi1=`.
- **Mecanismo del PUSCH:** el código lo confirma. El gNB saca del UL-SCH los RE de CSI part 1 (`lib/ran/pusch/ulsch_info.cpp:319-322`, `ulsch_demultiplex_impl.cpp:382-404`). Si la cantidad de RE de CSI del UE no coincide con la que espera el gNB, se rompe el CRC del UL-SCH.
- **Problema:** para el PUSCH, la evidencia no distingue entre "el UE no manda CSI" y "el UE manda CSI de otro tamaño".

## Hallazgos
1. **(Media) El PUSCH no distingue "no manda CSI" de "manda CSI de otro tamaño".**
   - El β está descartado: los betaOffsets son semiestáticos, con índice 9 (`serving_cell_config_factory.cpp:118-126`), y `dynamic_beta_offsets = false` (`ue_configuration.cpp:158`).
   - El tamaño del payload no está descartado.
   - Lo que sí indica "no hay transmisión" es el PUCCH: el F2 HARQ+CSI no tiene energía en el DM-RS (−5 dB), y en el mismo recurso el F2 con solo HARQ llega a +32 dB (`134203`, slots 768.7 y 768.8).
   - Si el UE calculara un CSI más grande que la capacidad del F2, podría descartarlo en el PUCCH (TS 38.213 §9.2.5.2) y mandarlo, de otro tamaño, en el PUSCH. Eso explicaría los dos síntomas.
2. **(Media) Hipótesis de configuración que el documento no menciona.**
   - Con 1 puerto, OCUDU configura `reportQuantity = cri-RI-PMI-CQI` sin `codebookConfig`, que solo se agrega con `nof_ports > 1` (`lib/scheduler/config/csi_helper.cpp:762-775`).
   - Un módem podría considerar inválida esa combinación y no generar el reporte, ni periódico ni aperiódico (D-014).
   - El Motorola la acepta.
3. **(Media) Falta estratificar por modulación y SINR.**
   - El PUSCH con CSI tiene 0 % de CRC OK en todas las franjas. El sin CSI, en las mismas franjas, va de 60 a 97 %.
   - La SINR media de los PUSCH con CSI fallados es más alta que la de los sin CSI fallados (22,6 contra 20,4 dB).
   - El scheduler no programa esos PUSCH en peores condiciones.
4. **(Media) La consecuencia está subestimada.**
   - El decodificador combina la retransmisión con los LLR guardados (`pusch_decoder_impl.cpp:126, 327-332`).
   - La retransmisión que sigue a un KO con CSI sale OK en el 10,1 % de los casos (1 528 de 15 147). La que sigue a un KO sin CSI, en el 29 % (15 963 de 55 072).
   - Es compatible con un soft buffer contaminado, pero no está probado.
5. **(Baja)** En la corrida de 13:29 hay 10 F2 HARQ+CSI, no 48. "652 de 655" corresponde solo a la corrida de 13:42.
6. **(Baja)** Por UE, el piso de los UE que sí mandan CSI es 91 %, no 66 %. En el Redmi la tasa es "≈ 0 %": hay 1 OK de 387 a las 18:42 del 3/11.
7. **(Baja)** Los 3 PUSCH con CSI y CRC OK de n78 (rnti 0x4612) traen `csi1=2222`. Si el UE omitiera siempre el CSI, no deberían existir. Encajan mejor con el hallazgo 1, aunque son pocos.
8. **(Baja)** Los ≈ 200 CSI "válidos" en el PUSCH también son falsos.
   - Por ejemplo, 64 son `csi1=1011` en ráfagas con el mismo TBS.
   - Cuadra con que el gNB lea bits de datos en los RE de CSI: el scrambling del PUSCH no depende del slot.
9. **(Baja)** "La SINR media de los inválidos es de −4,5 a −4,6 dB": en n78 el 24/11 da −4,9 dB.
10. **(Baja)** Que el F2 HARQ+CSI no tenga energía no descarta que el UE mande ese ACK en otro recurso, donde el gNB no escucha.

**Búsqueda web:** sin antecedentes en srsRAN, OCUDU ni OAI.

## Integración (Claude, 2026-12-03)
**Verificado por Claude antes de integrar:**
- `csi_helper.cpp:762-775`: con 1 puerto, `cri_ri_pmi_cqi` queda sin `codebook_cfg`. Es correcto.
- La estratificación del hallazgo 3, recontada en el log de n78 del 24/11:

  | Modulación | SINR | PUSCH con CSI: OK | PUSCH sin CSI: OK |
  |---|---|---|---|
  | 256QAM | 20–30 dB | 0 de 8 696 | 60,5 % |
  | 256QAM | ≥ 30 dB | 0 de 732 | 93,9 % |
  | QPSK | 10–20 dB | 0 de 722 | 97,0 % |
  | 64QAM | 20–30 dB | 0 de 1 416 | 84,1 % |

**Cambios:**
- **Investigación:** se integraron los 10 hallazgos.
  - La conclusión se suavizó: en el PUCCH no hay transmisión, y en el PUSCH la cantidad de RE de CSI no coincide.
  - Los hallazgos 2 y 4 quedan como hipótesis o efecto probable, sin pruebas nuevas.
- **`PROYECTO.md`:** se suavizó la misma afirmación.
