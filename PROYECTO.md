# Proyecto: celda 5G NR SA con USRP B210

*Memoria entre sesiones. Solo la edita Claude. Última actualización: 2026-11-12.*

## Objetivo
Desplegar desde cero una celda 5G NR Standalone (Opción 2, Release 15) en un entorno de RF autorizado o controlado, y lograr que un celular con SIM de laboratorio se registre, obtenga IP y navegue. Después, medir throughput, latencia y jitter y compararlos con 2G (EDGE) y 4G (LTE) del mismo grupo.

## Alcance
- Radio USRP B210 por USB 3.0, gNB OCUDU/srsRAN Project, núcleo Open5GS v2.8.0 + MongoDB, NAT del kernel Linux, PLMN 722/999.
- La implementación va dentro de Docker, por consigna de los docentes.
- Antes de implementar cualquier cosa se le pregunta al usuario.
- Cada decisión se justifica con teoría y especificaciones (TS 38.211, 38.213, 38.321, 38.331).
- Cada etapa se cierra con evidencia: sincronización, acceso, registro, sesión PDU, tráfico IP y mediciones.
- Nada de `~/red5g` se reutiliza: sus resultados son solo antecedente.

## Entorno (relevado 2026-10-30, `tachoPC`)
| Ítem | Valor |
| :--- | :--- |
| Sistema | Debian 13 (trixie), kernel 6.12.113 |
| CPU / RAM / disco | Intel i3-1005G1 (2C/4T, AVX2 y AVX-512) / 7,3 GiB / 86 GB libres |
| USRP B210 | Serie 31677B2, rev. 4, FW 8.0, FPGA 16.0, sin GPSDO. **USB 3.0 confirmado** (5000 Mb/s) tras cargar firmware con `uhd_usrp_probe`, sin transmitir. Aparece en USB 2.0 (`Cypress WestBridge`) hasta cargarlo; hay que repetirlo tras cada desconexión |
| UHD | 4.8.0 instalado (`uhd-host`, paquete Debian) |
| Instalados | docker, git, pcscd, pcsc-tools |
| No instalados | Open5GS, MongoDB, gNB, tmux, iperf3, tshark |
| Ajustes del host | governor `powersave`; `wmem_max` 1 MB y `rmem_max` 50 MB; `ip_forward` = 1 |
| Docker | Contenedores 4G detenidos (`srsran-4g`, `srsran_4g`) |
| `~/red5g` | **No existe en esta PC**: está en la PC de un compañero |

## Entorno 2: PC de Santi (desde 2026-11-03)
Acceso por SSH, con contraseña (usuario e IP en `CONTEXTO_ANTECEDENTES.local.md`, fuera del repo). **La contraseña no va en el repo: la da el usuario.** Ubuntu, kernel 6.14, 12 hilos con AVX2 y 60 GiB de RAM. Proyecto en `~/Descargas/Moviles/5G/red5g-docker`, con `screen` instalado. Claude puede leer por SSH, pero Claude Code le bloquea arrancar la celda allá: `start.sh` y `stop.sh` los corren las personas en esa PC. **Santi tiene su propio `srsran-5g`, con `restart: unless-stopped` y acceso al USB: si se levanta, compite por la B210.** Detalle en `sesiones/2026-11-03_pc-santi.md`.

## A definir (lo decide el usuario)
1. **Entorno de RF:** definido: jaula de Faraday (2026-10-30). Falta confirmar que la B210 esté adentro antes de cada transmisión.
2. **Celulares:** desde el 2026-11-12 se usan **Xiaomi Redmi Note 14 5G y Motorola Edge 30**; **el OnePlus 13 ya no se usa** (decisión del usuario). El Motorola todavía no se probó con PLMN 001/01 (con 722/999 no generó PRACH, D-008). En el Redmi, SA se activa con `*#*#4636#*#*` → `NR only` y, si la opción de SA no aparece, con `*#*#726633#*#*` (ver `sesiones/2026-11-12_panel-sa-redmi.md`).
3. **Entregable:** informe final en LaTeX/PDF (`informe/informe_final.pdf`), redactado el 2026-11-04 a partir de `informe/prompt_informe_final.md`. Fecha de entrega sin definir.
4. **SIM:** se usan las que hay; falta leerlas (el usuario las conecta al lector). Ver Riesgos.
5. **Acceso a `~/red5g`:** copia de solo lectura, si se quiere consultar más allá del docx.

## SIM leídas (solo lectura, con `scripts/leer_sim.py`)
| Fecha | ICCID | IMSI | MNC en EF_AD | AcT 722/999 | 5G |
| :--- | :--- | :--- | :--- | :--- | :--- |
| 2026-10-30 | …0010 | 722999000000001 | 3 dígitos | E-UTRAN, UTRAN, GSM; sin NG-RAN | Sin DF_5GS, EF_UST de 11 bytes |
| 2026-10-30 | <ICCID> | 722999000000003 | 3 dígitos | E-UTRAN, UTRAN, GSM; sin NG-RAN | Sin DF_5GS, EF_UST de 11 bytes. **Regrabada el 2026-11-02, ver abajo** |

Estado al 2026-11-02 (K/OPc confirmadas por AUTHENTICATE en SIM 3 y SIM 4; ADM en ref. `0x0C` aceptada en ambas; copias previas en `evidencia/sim/`):

| SIM | ICCID | IMSI | PLMN | AcT | Abonado | Uso |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| SIM 1 | …0010 | 722999000000001 | 722/999 | Sin NG-RAN | Cargado | Referencia, sin tocar |
| SIM 3 | …0374 | 001010000000003 | 001/01 | NG-RAN + E-UTRAN | Cargado | Redmi |
| SIM 4 | …0044 | 001010000000004 | 001/01 | NG-RAN + E-UTRAN | Cargado | Era del OnePlus 13; pasa al Motorola Edge 30, que se registró con 001/01 el 2026-11-12. Grabada con OYEI en Windows, luego por APDU |

## Versiones
| Componente | Versión | Estado |
| :--- | :--- | :--- |
| Open5GS | v2.8.0 | Fijada por el proyecto |
| UHD | 4.8.0 en el host; 4.9.0.1 en el Dockerfile oficial de OCUDU | Propuesta: usar la del contenedor. Probado en el host solo para cargar firmware |
| OCUDU (ex srsRAN Project) | `release_26_10` (`e0db566`) | Propuesta, sin decidir: tag oficial más reciente. "OCUDU 26.10" es este tag; "OCUDU 2.10" no existe. Ver `investigacion/2026-10-30_verificacion-claude.md` |

## Decisiones
| ID | Fecha | Decisión | Justificación | Aportó |
| :--- | :--- | :--- | :--- | :--- |
| D-001 | 2026-10-30, act. 2026-11-05 | El repo git versiona lo nuevo más los documentos propios sin claves de la raíz (`Diagramas_UL_DL_Paging_5G.{md,html}`, `DFT-s-OFDM_explicacion.html`, `generar_html.py`). El resto del material previo, `.env` y `CONTEXTO_ANTECEDENTES.local.md` quedan excluidos. Desde el 2026-11-04 el repo está en GitHub (`inatali074/Celda_5G_USRP_B210`) y desde el 2026-11-05 es público, para que lo descarguen compañeros sin cuenta | Varios contienen claves de SIM; también son pesados o de terceros. Sin referencia a TS: decisión de organización. Público: pedido del usuario | Claude |
| D-002 | 2026-10-30 | Implementación en Docker | Consigna de los docentes. Sin referencia a TS | Usuario |
| D-003 | 2026-10-30 | Preguntar antes de implementar, siempre | Pedido del usuario. Sin referencia a TS | Usuario |
| D-004 | 2026-10-30 | La prueba sin radio usa n3 FDD, 20 MHz, 106 PRB, μ=0, CP-OFDM en UL. No fija la banda de radio | srsUE rechaza SCS común distinto de 15 kHz (`rrc_nr_procedures.cc:439`), así que n78 μ=1 no se puede probar por ZMQ. Numerología: TS 38.211 §4.2 | Codex, revisó Claude |
| D-006 | 2026-10-30 | Primera celda: n78 TDD, ARFCN 635000 (3525 MHz), 20 MHz, μ=1, CP-OFDM en UL, TX/RX 50/40 | Fuera del bloque atribuido a Personal; barrido sin portadoras visibles (no concluyente en señales débiles). CP-OFDM primero para cambiar una sola cosa. Numerología: TS 38.211 §4.2; SSB caso C: TS 38.213 §4.1 | Claude, Codex |
| D-005 | 2026-10-30 | Se abandona la prueba con srsUE; se pasa a la celda real con celulares. Los servicios `gnb-zmq` y `srsue` quedan en el compose, sin usar | Tres corridas bloqueadas antes de la búsqueda de celda, sin causa identificada. El objetivo son celulares reales. Sin referencia a TS | Usuario, a propuesta de Claude |
| D-007 | 2026-11-02 | NG-RAN y PLMN se graban por APDU desde Linux (`scripts/grabar_ng_ran.py`, `grabar_plmn.py`). K y OPc solo con OYEI en Windows | Los archivos usan UPDATE BINARY con ADM (TS 31.102 §4.2.5, §4.2.53, §4.2.54). El Ki LTE usa un comando propietario | Claude, revisó Codex |
| D-008 | 2026-11-02 | Para las pruebas con celulares se usa PLMN 001/01 en vez de 722/999. **Se aparta de lo fijado en Alcance; hay que justificarlo en el informe** | Con 722/999 el Redmi y el Motorola no generaron PRACH con NG-RAN grabado. Con 001/01 el Redmi registró al primer intento y el OnePlus también. No se identificó por qué el módem los trata distinto | Claude, aprobó usuario |
| D-009 | 2026-11-02 | Consola de control con `start.sh`, `stop.sh` y GNU screen, 4 paneles | Pedido del usuario. `screen` ya estaba instalado; `tmux` no. Sin referencia a TS | Usuario, revisó Codex |
| D-011 | 2026-11-03 | Se sigue en la PC de Santi. Prueba con log reducido: `gnb_b210_00101_csiaper_logw.yml` (`all_level: warning`; MAC, RRC y NGAP en `info`) | El i3 con 7 GiB tenía swap y fallas de tiempo real. El log en `info` escribía unos 3 MB por minuto, y la mitad era PHY. Sin referencia a TS | Usuario, Claude. Sin revisión de Codex |
| D-010 | 2026-11-02 | Configuración activa de prueba: `gnb_b210_00101_csiaper.yml` (CSI aperiódico, tx_gain 80, clock_ppm −1,87) | Con CSI periódico el gNB corta a los 3 s por CSI sin decodificar. Sin CSI-RS hubo más reconexiones. No es la configuración final | Claude, aprobó usuario |
| D-012 | 2026-11-03 | `clock_ppm: 0` en vez de −1,87 | En OCUDU `release_26_10`, `clock_ppm` corrige solo la portadora y no el muestreo (`ru_sdr_config_translator.cpp`). Con −1,87 el gNB pide TA positivos sin parar (+2,2 a +3,8 pasos/s, paso 0,26 µs, TS 38.213 §4.2) y las conexiones duran 3-10 s; con 0, ~0 pasos/s y ~60 s. El ejemplo oficial para B210 sin reloj externo usa 0. Ver `investigacion/2026-11-03_analisis-cortes-claude.md` | Claude, revisó Codex, aprobó usuario |
| D-013 | 2026-11-03 | `start.sh` recibe la configuración como argumento, verifica el montaje y ya no pide `si` | `GNB_CONFIG` no llegó en 5 arranques. El usuario pidió quitar la confirmación: quien lo ejecuta ya decidió transmitir. Sin referencia a TS | Usuario, Codex, Claude |
| D-014 | 2026-11-03 | Con el Redmi, CSI periódico con `pucch.max_consecutive_kos: 100000` | El Redmi no envía CSI ni aperiódico (0 PUSCH OK de ~10 000 con pedido de CSI) ni periódico (~0,4 % de F2 decodificados). El OnePlus sí. Con el umbral alto, el CSI faltante no dispara RLF | Claude, aprobó usuario |
| D-015 | 2026-11-03 | **Mitigación provisoria:** en las pruebas, el Redmi va con **VoLTE activado y tipo de red `NR only`** (`*#*#4636#*#*` → Información del teléfono). Es un arreglo del lado del teléfono, no de la red | **Lo observado:** en n3, el Redmi tuvo 5 pérdidas de servicio entre 59,991 y 60,022 s después de obtener servicio (`+CIEV: 3,1` → `3,0`). En los extractos no hay una liberación previa de la red, y después escanea LTE comercial. Con `NR only` superó ese patrón: 338,7 s en n3 (terminó por RLF "RLC max ReTxs") y 345,3 s en n78 (sin RLF hasta parar el gNB). **Hipótesis principal, sin demostrar:** recuperación de voz/IMS. Open5GS v2.8.0 anuncia IMS VoPS = 1 fijo (`src/amf/gmm-build.c` L113-118) y no hay IMS. TS 24.501 V15.7.0 §4.3.2 y §4.9.2 prevén que un UE *voice centric* sin voz en un plazo definido por el fabricante deshabilite N1 y busque E-UTRA. **Falta verificar:** el *usage setting* del Redmi, el temporizador interno y si el OnePlus (cortes a ~35-37 s del registro) responde a la misma causa. `NR only` también bloquea otras políticas de selección de RAT, así que su éxito no distingue entre ellas. Revisión: `revisiones/2026-11-03_codex-conclusion-voz.md` | Claude, propuesta de Gemini (`NR only`), revisó Codex, aprobó usuario |
| D-016 | 2026-11-03 | Dashboard web en el contenedor `dashboard` (`127.0.0.1:8080`): `index.html` del panel del compañero con backend propio (FastAPI). La web no arranca ni frena la red, no usa sudo ni el socket de Docker y no muestra datos simulados | Pedido del usuario. El `server.py` del compañero se descartó: salteaba `start.sh`, usaba `sudo -n docker`, permitía inyectar código y mezclaba los UEs. Sin referencia a TS | Usuario, Codex (código), Claude (revisión) |
| D-017 | 2026-11-03 | En la subida se mantiene **CP-OFDM de forma provisoria**. DFT-s-OFDM funciona con los dos teléfonos (`gnb_b210_00101_csiper_ppm0_kos_sinmetricas_dfts.yml`), pero no se usa por defecto | A/B/A en tachoPC (una corrida por tramo): 8,7 / 12,7 / 14,8 Mbit/s de subida TCP. **No hay evidencia suficiente para adoptarlo por rendimiento.** A1 tuvo otras condiciones de enlace: SINR media de ~19 dB, contra ~27 dB en B y A2. Se había supuesto que la reducción de PAPR (TS 38.211 §6.3.1.4) no aportaba porque el UE no estaba limitado en potencia. **El 2026-11-17 el PHR lo contradijo:** con un iperf3 de subida en CP-OFDM, el PHR del Redmi bajó de 9–12 dB a 0–2 dB y la SINR del PUSCH de ~34 a ~21 dB (`evidencia/06_mediciones/2026-11-17_iperf_ul_phr.txt`). TS 38.101-1 V15.17.0, tabla 6.2.2-1, le da a DFT-s-OFDM solo 1–2 dB menos de MPR que a CP-OFDM, y la A/B/A tuvo una corrida por tramo: la falta de mejora queda sin causa demostrada. **El 2026-11-20 se midió con DFT-s-OFDM** (`evidencia/06_mediciones/2026-11-20_iperf_ul_phr_dfts.txt`): el UE también queda en P_CMAX (PHR mediana −7 dB), SINR 24,3 dB contra 21,9 dB, tasa 11,8 contra 13,1 Mbit/s, con 10 veces más UL busy. Sin ventaja medible en la jaula; se mantiene CP-OFDM. En OCUDU, `enable_transform_precoding` también activa `msg3_transform_precoder` y fija 1 capa (`du_high_config_translators.cpp` L784 y L888-898). Detalle: `evidencia/06_mediciones/` | Claude, aprobó usuario |
| D-018 | 2026-11-06 | `start.sh` sin argumento muestra un menú con cuatro configuraciones: n78 TDD y n3 FDD, cada una con CP-OFDM o DFT-s-OFDM (`gnb_b210_00101_{n78,n3}_{cpofdm,dfts}.yml`), todas con métricas JSON y volcado IQ. Se borraron las variantes repetidas (etiqueta `antes-menu-2026-11-06`) | Pedido del usuario. Dentro de cada banda difieren solo en `enable_transform_precoding` (TS 38.211 §6.3.1.4). n3 con DFT-s-OFDM nunca se probó en el aire | Usuario, Codex (código), Claude (revisión) |
| D-019 | 2026-11-06 | El EVM de subida se mide de las constelaciones IQ (`iq.py`); el gNB queda con `pusch_sinr_calc_method` por defecto (`post_equalization`) | En OCUDU `release_26_10`, esa SINR fija el MCS de subida (`ue_link_adaptation_controller.cpp:141`) y la potencia del PUSCH (`pusch_power_controller.cpp:180`): cambiarla a `evm` altera la radio. Para DFT-s-OFDM se usa el DMRS de TS 38.211 §6.4.1.1.1.2 y la IDFT inversa de §6.3.1.4 | Claude, aprobó usuario |
| D-020 | 2026-11-12 | Se usan el Redmi y el Motorola; el OnePlus se deja de usar. La SIM 4 pasa al Motorola | Decisión del usuario. P-005 queda sin efecto | Usuario |
| D-021 | 2026-11-12 | **IMS en Docker para VoNR** (perfil `ims`): Kamailio P/I/S-CSCF, PyHSS, MySQL y DNS adaptados de `herlesupreeth/docker_open5gs` (BSD-2), con Open5GS v2.8.0 en `open5gs-5gc-ims.yml` (DNN `ims` 10.46.0.0/24, 5QI 5, P-CSCF 10.53.2.21). MSISDN 1003 (SIM 3) y 1004 (SIM 4). Etapa 1 sin N5 | Voz con el marcador nativo en 5G SA solo es posible por IMS (el 5GC no tiene dominio de circuitos, TS 23.501). Etapa 1 aísla el registro (TS 24.229) antes del flujo GBR de voz (5QI 1). Plan: `revisiones/2026-11-12_codex-plan-ims.md` | Usuario, Codex, Claude |
| D-022 | 2026-11-20 | **La celda se inicia desde el panel** (reemplaza la parte de D-016 que impedía controlar la red). El ícono "Celda 5G" (`scripts/instalar_lanzador.sh`) abre `scripts/lanzador.sh`: pide el governor, levanta el núcleo y el panel sin radio y deja corriendo `scripts/control_red.py`. Ese servicio corre **en el host, fuera de Docker**, escucha solo en `127.0.0.1:8090` y acepta 4 opciones fijas (las del menú de `start.sh`, con SIP/IMS) o frenar; corre `start.sh ... --sin-preguntas` y `stop.sh --solo-radio`. El contenedor del panel sigue sin sudo ni socket de Docker. Cerrar el lanzador apaga todo | Pedido del profesor: iniciar y cambiar la configuración sin la terminal. Se descartó darle el socket de Docker al panel, porque equivale a root y los teléfonos de la celda pueden abrir el panel. Defensas: Host y Origin exactos, POST JSON con preflight CORS, panel con `frame-ancestors 'none'`, opción traducida a un archivo de una lista fija, sin shell. **Riesgo aceptado:** no autentica al operador, así que cualquier proceso local puede mandar órdenes (PC de un solo usuario). Revisión: `revisiones/2026-11-20_codex-inicio-desde-panel.md` (se aplicaron todos los hallazgos salvo la credencial por sesión). Sin referencia a TS | Usuario, profesor, Claude; revisó Codex |

## Propuestas pendientes de decisión
| ID | Propuesta | Justificación | Falta verificar |
| :--- | :--- | :--- | :--- |
| P-001 | Empezar por **n78 TDD, 20 MHz, μ=1, 51 PRB**, con UL DFT-s-OFDM como objetivo a validar | Es la única configuración con la que un celular comercial llegó al AMF. Numerología: TS 38.211 §4.2-4.3; SSB: TS 38.213 §4.1; precodificación: TS 38.211 §6.3.1.4 | Bandas SA de los celulares. Contradice el diseño n3 FDD del diagrama: cambia lo que se defiende ante el profesor |
| P-002 | Definir la **frecuencia** recién con el entorno de RF elegido | 3489,42 MHz cae en el bloque de Personal y atrajo celulares ajenos | Bloques adjudicados, barrido en recepción |
| ~~P-003~~ | **Descartada por decisión del usuario (2026-12-03): no se hace.** Confirmar la hipótesis de la voz y, si se confirma, resolverla del lado de la red: (0) prueba A/B/A cambiando solo el Redmi a *data centric* con LTE permitido, si el firmware lo deja; (b) A/B/A con IMS VoPS 1→0→1 en una imagen de prueba de Open5GS, verificando el NAS transmitido; (a) IMS en Docker (Kamailio + PyHSS) más la DNN `ims` | La hipótesis principal de D-015 no está demostrada (revisión de Codex). Una salida que se adelanta o se atrasa de forma reproducible apoyaría la intervención del subsistema de voz | Si existe el ajuste *data centric*; esfuerzo de (a); (b) requiere reconstruir la imagen |
| P-004 | Tiempo real, en las dos PC: cerrar Brave y Spotify durante las corridas, governor `performance` (en tachoPC ya se puso con sudo el 2026-11-03; se pierde al reiniciar) y revisar buffers USB y de red. Investigar en OCUDU por qué **"UL processor is busy"**, una vez que aparece, persiste hasta el final de la corrida. **Causa encontrada el 2026-11-17 en el código de OCUDU** (`evidencia/09_ul_busy/`): los 20 procesadores de subida se asignan por turno y uno que no recibe los 14 símbolos de su slot queda trabado sin recuperación; cada uno descarta 1 de cada 20 pedidos. El primer procesador se traba 0,19–0,27 s después del primer PRACH, en las 3 corridas con la celda recién arrancada (13/11 y 17/11); no se identificó qué parte del acceso lo provoca. Mitigación: reiniciar el gNB si aparece más de un procesador trabado (~7 fallas por segundo es el mínimo). La prueba A/B/A con `main_pool: nof_threads: 2` en tachoPC (hoy 1) se descartó por falta de tiempo (decisión del usuario, 2026-11-17). Por decisión del usuario (2026-11-17) no se hace una configuración sin volcado IQ ni con log en `warning` | Ese mismo día: en la PC de Santi, a las 20:40, la subida quedó trabada (0 PUSCH y 0 PUCCH en 2 min). Por la noche, en tachoPC y **sin métricas**, "UL busy" apareció en 2 de 3 corridas después de perturbaciones de tiempo real, persistió hasta el final y su tasa varió con el tráfico (10-60 por segundo). En B hubo ráfagas y no apareció. En `fapi_to_phy_fastpath_translator.cpp`, la falla aparece cuando el repositorio de PDU del slot sigue ocupado. Con "UL busy" activo, el ping tuvo 22 % de pérdida. La aparición coincidió en parte con una bajada de 42 Mbit/s, contra ~54 en las anteriores | En la PC de Santi, sudo requiere el permiso de Santi |
| ~~P-005~~ | **Sin efecto desde el 2026-11-12 (D-020): el OnePlus no se usa más.** `NR only` en el OnePlus por `adb shell am start -n com.android.phone/.settings.RadioInfo` | OxygenOS bloquea `*#*#4636#*#*`. En n78, el OnePlus tuvo RLF a los 37,4 y 35,2 s del registro. Pide la DNN `ims` y se la rechazan, pero no está probado que esa sea la causa | Depuración USB en el OnePlus |

## Riesgos
- **RF, criterio de los docentes (informado por el usuario, 2026-10-30):** la jaula puede dejar pasar señales de una torre cercana, y consideran que no llegaría a la población por la jaula, la lejanía del laboratorio de zonas urbanas, la baja potencia de la SDR y la poca ganancia de las antenas. Por eso ver señal comercial no prueba que la jaula esté abierta. No se puede comparar adentro y afuera: la jaula es del laboratorio y no se pueden abrir las puertas para probar, así que su atenuación queda sin medir y el barrido de hoy es solo la línea de base dentro de la jaula.
- **RF:** ambas bandas están licenciadas. En pruebas previas, celulares de Personal intentaron registrarse en la celda, así que la señal salía del laboratorio. No se transmite hasta definir el entorno.
- **SIM:** **una LY14 sin DF_5GS se registró en SA el 2026-10-30 en el Redmi, lo que refuta la causa raíz del docx. El Motorola la ignora con esa SIM, lo que apoya la hipótesis del perfil de módem.** Antes, las tarjetas LY14 sin DF_5GS ni servicios 5G en EF_UST no habían buscado la celda. El docx de antecedente lo da por causa raíz, pero también sigue abierto el perfil del módem para un PLMN desconocido. Hay que verificar en TS 31.102 y TS 33.501 si esos servicios son realmente obligatorios.
- **CPU:** ~~2 núcleos a 20 MHz pueden no alcanzar~~. **Descartada como causa principal el 2026-11-03:** en la PC de Santi (12 hilos) el gNB usa ~110 % sobre 1200 % y los cortes son iguales. **Pero el tiempo real sigue siendo un riesgo:** en una corrida n3 el procesador de UL se trabó y la celda dejó de aceptar UEs (P-004). Con Brave y Spotify abiertos hubo de 1300 a 36 000 fallas por corrida. En tachoPC, con 4 hilos y sin métricas, "UL processor is busy" apareció después de perturbaciones de tiempo real y persistió (P-004). **2026-11-12:** con el volcado IQ y el log en `info` que este requiere, tachoPC tuvo 500–4500 fallas por minuto y la CPU al 85–90 %, aun con el governor en `performance`. **2026-11-17:** "UL processor is busy" es una pérdida de procesadores de subida sin recuperación, el primero se traba de forma reproducible en el primer acceso del teléfono (P-004); el volcado IQ no es la causa directa.
- **Jaula:** desde adentro, el Redmi ve celdas LTE comerciales (B2, B4, B5, B7 y B28; PLMN 722-310 en el MDLog) y la PC mantiene el WiFi. Confirma que la atenuación es limitada.

## Antecedentes (no reutilizados, a reverificar)
Según `Prueba_configuracion_Drive_5G.docx` (29/10): ZMQ + srsUE funcionó de punta a punta; por aire en n78 un celular de Personal llegó al AMF; n3 no tuvo ningún PRACH real; DFT-s-OFDM y NEA2 quedaron sin validar con celular; B210 serie 31677B2 con `clock_ppm` −1,87 medido.

## Estado actual
**Camino completo logrado el 2026-11-02 con PLMN 001/01:** registro, sesión PDU, IP y navegación por NAT en un Redmi Note 14 5G y sesión con IP en un OnePlus 13, con la celda n78 TDD en Docker. **La conexión no es estable todavía:** se corta cada pocos segundos o decenas de segundos, por lo que aún no se puede medir throughput, latencia ni jitter.

**2026-11-03:** el proyecto quedó instalado en la PC de Santi, con la B210 en USB 3. Con la misma configuración, **el patrón de cortes es igual:** unas 130 transmisiones de bajada por minuto agotan los 4 reintentos HARQ, hay unas 80 fallas de tiempo real (`late` y `underflow`) por minuto y unas 2 RLF por minuto, por CRC o HARQ-ACK. Todo eso con la CPU casi libre. La bajada falla más seguido que lo que explica el tiempo real, y eso apunta a la radio o a la sincronización. **La prueba con log reducido sigue pendiente:** en 3 intentos el gNB arrancó con la configuración vieja, porque `GNB_CONFIG` no llegó a `start.sh`. La celda quedó apagada al cerrar la sesión: `stop.sh` corrió a las 18:43 UTC y se verificó por SSH.

**2026-11-03, tarde:**
- **El corte de los ~60 s quedó mitigado del lado del teléfono (D-015).** `clock_ppm 0` (D-012) llevó las conexiones de 3-10 s a ~60 s, y el kos alto (D-014) quitó las RLF por CSI.
- Lo que quedaba lo inicia el teléfono: con `adb logcat` se vio que el módem del Redmi pierde servicio a los 59,99-60,02 s (5 ciclos en n3), sin una liberación previa de la red, y después busca LTE. **La hipótesis principal es la voz IMS** (anunciada, pero inexistente); falta confirmarla (P-003).
- Con `NR only`, el Redmi duró 5 min 39 s en n3 y 5 min 45 s en n78.
- **n3 FDD funciona por primera vez** (`gnb_b210_00101_n3_ppm0_kos.yml`).
- Pendientes:
  - el OnePlus sin `NR only` (P-005);
  - el tiempo real en la PC de Santi (P-004);
  - la solución de red (P-003);
  - las mediciones de throughput, latencia y jitter, que ya se pueden intentar.

**2026-11-03, noche (tachoPC):**
- **Dashboard en `http://localhost:8080`** (D-016).
- **Primeras mediciones** (n78 TDD, Redmi en `NR only`; configuración `..._sinmetricas.yml`):
  - subida TCP de ~14,8 Mbit/s;
  - bajada TCP de ~54 Mbit/s;
  - RTT mínimo y mediano de 17 y 28 ms, medidos con la celda ya degradada.
- **DFT-s-OFDM funciona con los dos teléfonos.** La prueba A/B/A no da evidencia para adoptarlo por rendimiento (D-017).
- **"UL processor is busy" también aparece sin las métricas JSON:** no son una condición necesaria, y su contribución no se determinó. Aparece después de perturbaciones de tiempo real y persiste (P-004). Hay que medir con la celda recién arrancada. Revisión: `revisiones/2026-11-03_codex-revision-dfts-ulbusy.md`.

**2026-11-04: informe final.**
- `informe/informe_final.pdf` (45 páginas, LaTeX en `informe/secciones/`, figuras con `informe/figuras/generar_figuras.py`).
- Revisado por Codex (`revisiones/2026-11-04_codex-revision-informe.md`, 29 hallazgos, ninguno crítico). Se integraron casi todos. Codex se equivocó en el reparto del rate matching: son 6 CB de 8392 bits y 1 de 8400.
- **Errores del prompt corregidos con la evidencia:**
  - en n3 con `NR only`, la sesión terminó por RLF a los 338,7 s, no al detener el gNB;
  - la bajada TCP es la tasa del emisor;
  - K/OPc se grabaron con OYEI, no por APDU.
- **Verificado en TS 38.211:** `prach-ConfigurationIndex` 159 = formato B4, subtrama 9 (slot 19). El alcance geométrico del PRACH es de ~2 km.
- **Hipótesis nueva para P-004:** con `zeroCorrelationZoneConfig` 0, los 64 preámbulos salen de 64 raíces ZC, y eso podría cargar el slot 19. ~~Se prueba subiendo ese parámetro.~~ **Descartada por decisión del usuario (2026-12-03):** la causa de P-004 se encontró en el código el 17/11 y esta prueba no se hace.
- Quedan 13 citas marcadas [verificar], de TS que no están en el proyecto, y la tabla EDGE/LTE para completar.

**2026-11-05:** repo público (D-001); central SIP Asterisk (internos 1001 y 1002, sin probar con los teléfonos); monitor de constelaciones y EVM en `/evm`, con el volcado IQ de la subida. Detalle: `sesiones/2026-11-05_sip-evm.md`.

**2026-11-06:** menú de `start.sh` con cuatro configuraciones (D-018) y EVM medido de IQ también para n3 y DFT-s-OFDM (D-019). Detalle: `sesiones/2026-11-06_menu-iq.md`.

**2026-11-12:**
- **El Redmi volvió a conectarse en SA** tras reactivar el modo SA, que el usuario había apagado el día anterior. Con el Redmi y el OnePlus juntos, el EVM medido fue de 4–6 % con una SINR del PUSCH de 24–30 dB.
- **El panel asocia RNTI ↔ IMSI por índice NGAP** (`ue=N` del gNB = `RAN_UE_NGAP_ID[N]` del AMF), lo que cubre los Service Request. También se corrigió su diseño.
- **La salida con código 139 de Open5GS es un aborto al apagar:** un hilo no termina en 3 s tras el SIGTERM (`ogs-thread.c:129`). Pasa en cada apagado y no afecta el funcionamiento.
- **El volcado IQ llegó a 7,9 GB en ~55 min**, más 449 MB de log del gNB. Se borró con la red apagada.
- **El panel muestra el nombre de la SIM** (SIM 3, SIM 4) en lugar del modelo de teléfono, así no depende de en qué teléfono esté cada una.
- **Primera corrida de la tarde (13:43 UTC):** el Motorola Edge 30 se registró con la SIM 4 y PLMN 001/01, y recibió IP (`10.45.0.4`) después de configurar el APN `Metodos1`. Con 722/999 no había generado PRACH (D-008).
- **Llamadas SIP entre el Motorola (interno 1001) y el Redmi (1002), en los dos sentidos**, más el eco del 600, con G.711. Es voz sobre IP en la sesión PDU por defecto (5QI 9), no VoNR. Evidencia: `evidencia/07_voz_sip/`.
  - El registro fallaba porque el teléfono tenía una contraseña distinta de la del servidor: se comprobó recalculando el Digest. Se cambiaron las contraseñas por otras fáciles de escribir a mano, en `config/secretos/sip_credenciales.conf`.
  - Android suspende Linphone en segundo plano: deja de contestar los `OPTIONS` de Asterisk y una llamada hacia ese teléfono recibe `404`. Hay que darle a Linphone batería "Sin restricciones" y datos en segundo plano.
- **La central SIP quedó integrada a los scripts:** `start.sh` pregunta si levantarla (por defecto, no) y la arranca antes del gNB; `stop.sh` la detiene. Se probó con un reinicio completo de la red.
- **Después de reiniciar la red, Linphone no se vuelve a registrar solo:** los teléfonos reciben IP nueva y tienen datos, pero no mandan `REGISTER`. Se resuelve con "Forzar detención" de Linphone y abrirlo de nuevo; `start.sh` lo recuerda.
- **IMS, etapa 1 (D-021, commit `ad4f3f3`):** el **Motorola (SIM 4, 1004) abrió la sesión `ims` (10.46.0.2) y se registró en IMS** con IMS-AKA sobre la USIM, IPsec con el P-CSCF y suscripción al evento `reg`. Evidencia: `evidencia/08_ims_registro/`.
  - **El Redmi no puede:** su configuración de operadora para 001/01 tiene `carrier_volte_available_bool = false` y Android no activa IMS. Sin root no se pudo cambiar: `cmd phone cc` da "Permission denied" y Pixel IMS 1.3.2 (con Shizuku) se cierra en HyperOS 3 / Android 16. Se desinstalaron las apps.
  - Codex escribió la integración; Claude corrigió dos errores al probarla sin radio (init de MySQL y montajes de los CSCF).
- **Al cierre, la red quedó apagada** y se borraron los volcados IQ de las corridas de la tarde (222 MB y 672 MB). Las imágenes IMS ocupan ~8 GB; quedan 51 GB libres.
- Las pruebas de las opciones 2–4 del menú quedan postergadas por decisión del usuario.
- Detalle: `sesiones/2026-11-12_panel-sa-redmi.md`.

**2026-11-13 y 2026-11-17:**
- **Panel:** ping e iperf3 como consola; grilla de recursos en vivo (últimos 400 slots, desde `Slot decisions`), PRB por teléfono y FFT de la celda (768 puntos, 612 usados en n78); CP del primer símbolo corregido a 66 muestras.
- **Norma:** TS 38.211 V15.10.0 (Rel-15) en `referencias/`, fuera de git.
- **Diagrama DFT-s-OFDM/IFFT de un compañero revisado:** usaba CP de 1/4 (es el extendido, solo μ=2), FFT 1536 a 30,72 MHz (da 20 kHz) y 106 PRB con DFT-s-OFDM (máximo 100). Versión corregida y detalle con fuentes y glosario: `Correcciones_Diagrama_DFT_IFFT.md`.
- **"UL processor is busy" explicado en el código** (P-004, `evidencia/09_ul_busy/`). Se borró el volcado IQ (5,2 GB).
- Detalle: `sesiones/2026-11-17_panel-grilla-dft-ulbusy.md`.

**2026-11-17, tarde:**
- **Revisión de Codex del diagrama DFT-s-OFDM:** se aplicaron 12 de 13 hallazgos.
- **Normas verificadas en la fuente:**
  - TS 38.214 §6.1.2.2;
  - TS 38.101-1 (tablas 5.3.2-1, 5.3.5-1 y 6.2.1-1);
  - TS 23.501, tabla 5.7.4-1;
  - TS 33.203 §7.1 y §8.2.
- **E.212 no reserva el MCC 001 para pruebas** (los MCC que empiezan con 0 son "reservados para uso futuro"). El informe ahora cita TS 38.508-1, tabla 4.4.2-3.
- **Ping con la celda recién arrancada**, en 3 corridas (`evidencia/06_mediciones/2026-11-17_ping_*`):
  - RTT mínimo de 7,7 a 10,0 ms y mediano de 21,6 a 27,9 ms;
  - una corrida tuvo un corte de ~7 s sin causa identificada.
- **"UL processor is busy" empieza en el primer acceso:** la primera falla aparece 0,19–0,27 s después del primer PRACH, de forma reproducible (P-004).
- **El Redmi no pide `ims` ni con la SIM 4,** la misma SIM con la que el Motorola sí lo hace, ni con un APN `ims` creado a mano. La causa está en el teléfono (`carrier_volte_available_bool = false` para 001/01), no en la SIM.
- **Por decisión del usuario, no se hacen** la comparación con EDGE/LTE ni VoNR etapa 2.
- **PHR medido (19:54 UTC, Redmi con SIM 3, CP-OFDM, iperf3 de subida):** el Redmi queda en su potencia máxima (PHR 0–2 dB) y la SINR cae de ~34 a ~21 dB; BLER de subida 21–43 %, con solo 36 fallas de UL busy en 16 s. Se corrigió el informe (D-017) y la versión citada de TS 38.101-1 (V15.17.0).
- Detalle: `sesiones/2026-11-17_ping-normas-ims-redmi.md`.

**2026-11-20:**
- **Inicio de la celda desde el panel (D-022):** ícono "Celda 5G", menú de configuración, Iniciar/Reiniciar/Frenar. Probado en la radio: reinicio de opción 1 a 2, frenar y cierre del lanzador. `stop.sh` ahora detiene núcleo y MongoDB de a uno (Open5GS sale con 139 y dejaba MongoDB andando).
- **Cierre del lanzador con la X:** Konsole manda SIGHUP; `docker compose` (Go) lo atiende aunque el lanzador lo ignore, cancela la espera y marca "Error while Stopping" mientras Docker termina solo (MongoDB llegó a parar antes que Open5GS). Arreglo: `setsid -w ./stop.sh </dev/null`. Probado sin radio: panel, Open5GS y MongoDB en orden y sin errores.
- **El gNB no cierra dentro de 15 s al frenar** (sale con 137, dos veces el 20/11): la espera pasa a 30 s en `stop.sh` y `start.sh`. Falta verlo con la celda al aire.
- **Guía de la consola del gNB** en el `README`.
- **PHR con DFT-s-OFDM:** un primer intento con el gNB degradado (~93 UL busy/s) no llenó el buffer y se descartó; repetido con el gNB recién reiniciado (ver D-017 e informe §9.5).

**2026-11-24 y 2026-11-25: escenario iperf de saturación** (`Escenario IPERF/`, informe en el Google Doc del Drive del escenario).
- **Capacidad medida:**
  - bajada: n78 ≈ 50 Mbit/s (70 % del pico) y n3 95 Mbit/s (84 %);
  - subida: n78 ≈ 15 Mbit/s, limitada por potencia (PHR < 0), y n3 ≥ 59 Mbit/s sin saturar.
  - Con sobrecarga, la cola RLC llega al tope de 6,2 MB y el RTT sube a 1–2 s.
- **El eslabón débil es el PUCCH:** `csi1=2222` es un CSI descartado por el detector GLRT (umbral 14, sin CRC). Verificado en el código de OCUDU `release_26_10`; en n3 pasa con más del 99 % de los PUCCH F2. **Scheduler (2026-12-03, mismo commit):** un CSI inválido no cambia el CQI guardado. El MCS de bajada sale del último CQI válido (CQI 3 hasta el primero), corregido por el OLLA con HARQ (+0,001 por ACK, −0,099 por NACK, como mucho ±4 escalones de CQI). Un CQI 0 válido corta la bajada y cancela las retransmisiones (`ue_cell.cpp`, `ue_channel_state_manager.cpp`, `ue_link_adaptation_controller.cpp`). **Corrección (2026-12-03, revisada por un subagente): no es falta de potencia.** El Redmi nunca transmite el F2 "solo CSI" en ninguna banda; −4,5 dB es el piso del estimador con ruido. **Segunda corrección (misma tarde, solo logs):** el 74 % "HARQ+CSI" de n78 eran F2 con solo HARQ-ACK (varios bits en TDD, sin CSI). **El gNB no recibe del Redmi ningún CSI, en ninguna banda.** En el PUCCH no hay transmisión. En el PUSCH, la cantidad de RE de CSI no coincide: lo más simple es que el UE no genere el reporte, aunque no se descarta que lo mande con otro tamaño.
- el F2 HARQ+CSI falla en n78 igual que en n3;
- el PUSCH que lleva CSI multiplexado falla casi entero (3 de 15 482 con CRC OK en n78 el 24/11, contra 66 % sin CSI), lo mismo que D-014.

Por modulación y SINR, el PUSCH con CSI da 0 % de OK en todas las franjas, contra 60–97 % sin CSI, así que no es el scheduler. Otros UE, entre ellos el Motorola, decodifican bien el CSI por F2 y por PUSCH (91–100 % de OK por UE), así que la causa está en el UE. Hay una hipótesis sin verificar: con 1 puerto, `cri-RI-PMI-CQI` va sin `codebookConfig` (`csi_helper.cpp:762-775`). Revisado por un subagente: `revisiones/2026-12-03_subagente-claude-csi-redmi.md`. Todos los CQI del Redmi son falsas alarmas del GLRT (≈0,4 %, bits al azar), también en n78, y cada PUSCH en una ocasión de CSI se pierde. Subir `p0_nominal` o los PRB del F2 no sirve. **Probado con la B210 en n3 (2026-12-03, 3 corridas):** `pucch.sinr_threshold: 0` elimina los CQI al azar (0 CQI en 70 s; MCS de 3 a 11 en lugar de 1 a 25). Cuesta 2 ACK de 5 815 y el 1,2 % de los SR: los F1 por debajo de 0 dB ya eran inválidos, así que la estimación previa de 5–8 % estaba mal. La configuración sin CSI también los elimina, pero saca el TRS. Es la opción recomendada para n3 (`gnb_b210_00101_n3_cpofdm_umbral0.yml`). El NOK de bajada no se pudo comparar: la carga fue distinta y la subida se saturó (`ovl`). Queda propuesto usar el Motorola para estudiar la adaptación por CQI (`investigacion/2026-12-03_pucch-f2-redmi-claude.md`, `revisiones/2026-12-03_subagente-claude-pucch-f2-redmi.md`). Con `-P 4` y `--bidir` hay RLF por HARQ-ACK KOs y RLC max ReTxs; después del corte, TCP queda en cero por el backoff del RTO.
- **DFT-s-OFDM contra CP-OFDM (D-017):** mismo techo en la rampa UDP; con TCP de subida en n78, +57 % y 4–5 dB más de SINR con DFT-s-OFDM. Medido en días distintos: el resultado es cualitativo y el +57 % es orientativo. No se repite en la misma sesión, por decisión del usuario (2026-12-03).
- **P-004:** el 24/11 n3 colapsó dos veces y la CPU quedó en "powersave" desde las 20:11.
- Detalle: `sesiones/2026-11-25_escenario-iperf.md`.

**2026-12-03: descartados por decisión del usuario.** No se hacen: la medición de calidad de la llamada SIP (retardo y pérdida de RTP; queda como limitación), la prueba de `zeroCorrelationZoneConfig`, P-003 y las pruebas del IMS del Redmi en el informe. Desde hoy el informe final lo editan los compañeros en el Drive; el LaTeX del repo ya no es el entregable.

**2026-12-03: apagado del gNB.** "Could not stop application after 5 seconds. Forcing exit." lo imprime el propio gNB (`signal_handling.cpp`): a los 5 s del SIGTERM se mata con SIGKILL (código 137). En los forzados, el apagado se traba en la parada de la radio: `radio_session_uhd_impl::stop()` espera un token de un stream de UHD que no se libera (prueba 2, ver más abajo). La primera versión decía "en las métricas o el control remoto", y era un error. Pasó en 5 de 14 apagados del 3/11 y en los 7 del escenario iperf. Consecuencias bajas: se pierden el NGReset y el F1 Removal. **Prueba con la B210 (mismo día):** el `raise(SIGKILL)` del watchdog no mata al gNB porque es el PID 1 del contenedor (pid_namespaces(7)); el proceso sigue vivo hasta el SIGKILL de `docker stop -t 30`, y de ahí el 137. Arreglo aplicado: `init: true` en `gnb-radio` (commit `93bb445`). Verificado con la B210 el mismo día: el PID 1 pasa a ser tini y el apagado forzado termina a los 4,96 s en lugar de 30 s; sigue dando 137 y el bloqueo sigue. **Prueba 2 (mismo día, B210, 3 corridas sin métricas JSON ni control remoto):** las 3 forzadas. La captura de los hilos con `docker exec` muestra:
- el hilo principal en la espera por sondeo de 1 ms de los streams de UHD (`rt_stop_event_source`);
- el USB sin mover datos;
- la capa física baja girando.

Qué token queda tomado no se identificó, porque hace falta la pila de cada hilo (gdb). Evidencia en `evidencia/10_apagado/`. Las pruebas se hicieron siempre con la B210: nada simulado, por decisión del usuario (2026-12-03) (`investigacion/2026-12-03_apagado-gnb-claude.md`).

## Punto de retorno TDD (2026-11-03)
Mejor configuración n78 TDD hasta hoy: la de la etiqueta git **`tdd-ppm0-2026-11-03`**, `gnb_b210_00101_csiper_ppm0_kos.yml` (n78, ARFCN 635000, 20 MHz, μ=1, PLMN 00101, tx 80, `clock_ppm 0`, CSI periódico con `pucch.max_consecutive_kos 100000`). Desde el 2026-11-06 ese archivo no está en el árbol: su equivalente es la opción 1 del menú, `gnb_b210_00101_n78_cpofdm.yml`, que solo le suma el volcado IQ (D-018). Para volver exactamente a la de antes: `git show tdd-ppm0-2026-11-03:config/gnb/gnb_b210_00101_csiper_ppm0_kos.yml`. El corte de cada ~60 s se evita con el teléfono en `NR only` (D-015).

## Próximos pasos
Ver "Para retomar" en `sesiones/2026-12-03_pucch-apagado.md` y en `sesiones/2026-11-25_escenario-iperf.md` (escenario iperf) y en `sesiones/2026-11-17_ping-normas-ims-redmi.md`. **El Redmi tiene la SIM 4: volver a la SIM 3 antes de la próxima prueba.** **Antes de medir:** reiniciar el gNB si aparece "UL processor is busy" (P-004). Quedan postergadas, por decisión del usuario, las pruebas de las opciones 2–4 del menú. La llamada SIP ya se probó (`evidencia/07_voz_sip/`); falta medir su calidad (retardo y pérdida de RTP). **VoNR:** la etapa 1 está hecha con el Motorola. La etapa 2 se descarta (decisión del usuario, 2026-11-17): el Redmi no activa IMS por su configuración de operadora, aun con la SIM 4 y un APN `ims`. Antes de una corrida larga con volcado IQ, conviene limitar su tamaño: crece ~8 GB por hora.
