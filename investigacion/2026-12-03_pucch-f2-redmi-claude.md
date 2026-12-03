# PUCCH F2 del Redmi: el CSI no llega por falta de transmisión, no por falta de potencia

Investigación de Claude, 2026-12-03. Solo lectura de logs del gNB (PC de Santi, `~/Descargas/Moviles/5gnacho/logs`) y del código de OCUDU `release_26_10` (`e0db566`). No se prendió nada.

## Pregunta
En el escenario iperf, en n3 más del 99 % de los PUCCH F2 (CSI periódico) salen inválidos (`csi1=2222`), con SINR de −4 a −6 dB. Se había propuesto subir `pucch.p0_nominal` o dar más PRB al F2. ¿Es un problema de potencia?

## SINR media por tipo de UCI (Redmi, un solo UE)
| Log | Banda | F1 con ACK | F1 con SR | F1 sin nada (DTX) | F2 válido | F2 inválido | PUSCH |
|---|---|---|---|---|---|---|---|
| 2026-11-25_173625 | n3 | 15,5 dB (405) | 11,1 dB (359) | −20,6 dB | −3,8 dB (55) | −4,6 dB (13 955) | 30,6 dB |
| 2026-11-25_175449 | n3 | 14,3 dB (27 571) | 13,9 dB (5 114) | −20,6 dB | −4,2 dB (180) | −4,6 dB (41 982) | 24,5 dB |
| 2026-11-24_195201 | n78 | 9,3 dB (110 524) | 10,2 dB (12 697) | −20,7 dB | +31,4 dB (40 224) | −4,5 dB (214 535) | 23,6 dB |
| 2026-11-25_180528 | n78 | 8,7 dB (7 902) | 12,9 dB (1 592) | −20,7 dB | +32,4 dB (1 164) | −4,5 dB (19 979) | 23,8 dB |

Entre paréntesis, cantidad de PUCCH o PUSCH.

## Lectura
1. **Potencia: no es el problema.** El F1 y el F2 usan la misma fórmula de potencia (TS 38.213 §7.2.1) y el mismo `p0_nominal` (−90 dBm, valor por defecto de OCUDU, `du_high_config.h:439`). Solo cambian ΔF_PUCCH y Δ_TF, que son unos pocos dB. El F1 del mismo teléfono llega con 9 a 15 dB. Un F2 a −4,5 dB es ruido: es lo que mide el estimador cuando el UE **no transmite** en ese recurso. En n78, cuando el F2 sí llega, llega a +31 dB.
2. **El F2 tiene dos estados: llega a +31 dB o directamente no llega.** No hay valores intermedios. Subir `p0_nominal` o agregar PRB no cambia nada si el UE no transmite.
3. **En n3, los pocos CSI "válidos" son falsas alarmas:**
   - los 180 del log de las 17:54 tienen SINR menor que 5 dB, y 145 de ellos menor que 0 dB;
   - los 4 bits salen repartidos casi al azar (0010, 1111, 1101, 1100…);
   - el CSI part 1 no lleva CRC (TS 38.212 §5.3.3.3), así que el detector GLRT deja pasar ruido con una probabilidad de alrededor del 0,4 %.

   Con esto se corrige lo que se dijo del scheduler en n3: el gNB no se queda con "el último CQI válido", sino con **CQI aleatorios salidos del ruido**, incluido algún CQI 0, que corta la bajada. Eso explica los saltos de MCS entre 0 y 26.
4. **El Redmi envía el F2 más seguido cuando tiene tráfico de subida.** Medido en n78 el 24/11, segundo a segundo:

   | PUSCH por segundo | Segundos | F2 válidos |
   |---|---|---|
   | 0 | 2352 | 0,6 % |
   | 1–49 | 2076 | 10,3 % |
   | 50–199 | 350 | 65,0 % |
   | 200 o más | 91 | 24,4 % |

   No es DRX, porque OCUDU lo deja desactivado por defecto (`drx_cfg.long_cycle = 0`, `du_high_config.h:136`) y nuestras configuraciones no lo activan. Es un comportamiento propio del teléfono: ya estaba registrado en D-014, donde el Redmi tampoco mandaba CSI aperiódico y el OnePlus sí. El 3/11, el Motorola (rnti 0x4603) mandó el 99,8 % de sus F2 a 24 dB en la misma celda. Con 200 o más PUSCH por segundo, el CSI coincide más con el PUSCH y viaja en él (UCI on PUSCH, TS 38.213 §9.3). Esa parte no se separó.

## Qué se puede hacer (propuesto, sin aplicar)
1. **Descartar las falsas alarmas con `cell_cfg.pucch.sinr_threshold`.** OCUDU trata como "nada detectado" a todo PUCCH con SINR menor que ese valor (`uci_indication_selector.cpp:71-79`, `du_high_config_cli11_schema.cpp:1477`). Así el scheduler se quedaría con el último CQI bueno más OLLA, en lugar de CQI al azar.
   - **Costo:** el umbral se aplica a todos los formatos. Con 0 dB se descartarían el 5,6 % de los F1 con ACK en n3 y el 7,4 % en n78, que el gNB tomaría como DTX y retransmitiría.
   - Conviene probar −2 y 0 dB y comparar la BLER de bajada y la tasa.
2. **Para estudiar la adaptación por CQI, usar el Motorola,** que sí manda CSI.
3. **Descartar `p0_nominal` y `f2_max_nof_rbs`** como solución para el Redmi.
## Fuentes externas
- [Análisis de logs de srsRAN CU/DU con srsUE (parte 2)](https://nuradiocncpts.wordpress.com/2025/01/20/srsran-cu-du-and-srsue-control-plane-log-analysis-part-2/): el gNB intenta decodificar un PUCCH F2 de CSI que el UE nunca transmitió, y la SINR baja es la señal de eso. Es la misma lectura que la de arriba, con srsUE.
- [srsRAN_Project, discusión #1088](https://github.com/srsran/srsRAN_Project/discussions/1088): un mantenedor explica que la SINR del PUCCH sale del estimador de canal, igual que en el PUSCH, y que con 1 PRB y 2 símbolos se estima con pocas muestras.
- [srsRAN_Project, issue #449](https://github.com/srsran/srsRAN_Project/issues/449): una falla que aparece con un modelo de UE (Quectel) y no con otros (Nokia, Samsung). Muestra que el comportamiento depende del UE, aunque no es el mismo síntoma.
- No se encontraron reportes específicos del Redmi ni del CSI periódico omitido en reposo con teléfonos comerciales. Tampoco hay nada en la lista srsran-users con esos términos.

## Otros datos que salieron del código
- `t310` vale 1000 ms y `n310` vale 1 por defecto en OCUDU (`du_high_config.h:1055-1060`). Es la fuente del "t310 (1 s)" de la guía de Santi.
- El control de potencia de lazo cerrado del PUCCH está desactivado por defecto (`enable_closed_loop_pw_control = false`, objetivo para F2 de 6 dB).
