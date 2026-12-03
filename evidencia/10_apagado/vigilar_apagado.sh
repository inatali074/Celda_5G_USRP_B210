#!/usr/bin/env bash
# Prueba 2 del apagado: lee en qué espera cada hilo del gNB durante el apagado.
# Solo lectura: docker exec (root dentro del contenedor) sobre /proc del gNB. No toca la radio.
# Disparo: el evento "kill" de docker (SIGTERM de stop.sh). Una salida por corrida en $SALIDA.
C=5g-gnb-radio-1
SALIDA=$HOME/vigilar_apagado
mkdir -p "$SALIDA"

leer_hilos() {  # $1 = pid del gNB dentro del contenedor
    docker exec "$C" sh -c '
        for t in /proc/'"$1"'/task/*; do
            st=$(sed "s/^.*) //" $t/stat)
            set -- $st
            # estado, utime, stime (ticks), cpu
            echo "$(cat $t/comm)|$(cat $t/wchan 2>/dev/null)|$1|${12}|${13}|${37}|$(cat $t/syscall 2>/dev/null | cut -d" " -f1)"
        done' 2>&1
}

corrida=0
while true; do
    # Esperar a que el gNB esté corriendo.
    until [ "$(docker inspect -f '{{.State.Running}}' $C 2>/dev/null)" = true ]; do sleep 1; done
    inicio=$(docker inspect -f '{{.State.StartedAt}}' $C)
    corrida=$((corrida + 1))
    f="$SALIDA/corrida_$(date +%H%M%S).txt"
    echo "Contenedor iniciado $inicio" >"$f"

    # PID del gNB dentro del contenedor.
    pid=""
    for _ in $(seq 1 30); do
        pid=$(docker exec $C sh -c 'for p in /proc/[0-9]*; do [ "$(cat $p/comm 2>/dev/null)" = gnb ] && echo ${p#/proc/}; done' 2>/dev/null | head -1)
        [ -n "$pid" ] && break
        sleep 1
    done
    echo "PID del gNB en el contenedor: ${pid:-no encontrado}" >>"$f"
    [ -z "$pid" ] && { sleep 5; continue; }

    # Muestra de referencia con la celda andando (a los 20 s).
    sleep 20
    { echo "=== referencia $(date -u +%H:%M:%S.%N)"; leer_hilos "$pid"; } >>"$f"

    # Esperar el SIGTERM de docker stop.
    # Con read y sustitución de proceso: $(... | head -1) esperaba el EOF de docker events y no volvía nunca.
    exec 3< <(docker events --filter container=$C --filter event=kill --since "$inicio" \
         --format '{{.Time}} {{.Actor.Attributes.signal}}')
    ev_pid=$!
    read -r ev <&3
    kill $ev_pid 2>/dev/null; exec 3<&-
    echo "=== kill de docker: $ev (detectado $(date -u +%H:%M:%S.%N))" >>"$f"

    # Muestras cada 0,2 s hasta que termine el contenedor (máx. 40 s).
    for i in $(seq 1 200); do
        [ "$(docker inspect -f '{{.State.Running}}' $C 2>/dev/null)" = true ] || break
        { echo "=== muestra $i $(date -u +%H:%M:%S.%N)"; leer_hilos "$pid"; } >>"$f"
        sleep 0.2
    done
    docker inspect -f 'Fin: Exit={{.State.ExitCode}} Finished={{.State.FinishedAt}}' $C >>"$f"
    docker logs -t --tail 4 $C >>"$f" 2>&1
done
