#!/bin/bash
# Лабораторна №5. Тестування навантаження UDP-трафіком (повна тривалість за методичкою)
#  - великі пакети (-l 65000, -b 70G, -t 500 с): навантаження на пам'ять
#  - малі пакети   (-l 1000,  -b 3G,  -t 360 с): навантаження на CPU
# Під час тестів перевіряємо, чи працюють інші функції вузла/мережі: затримка ping та відповідь веб-сервера роутера.
cd "$(dirname "$0")"; P=l5s; PC1=${P}pc1; PC2=${P}pc2; RT=${P}rt
../common/topo.sh up $P; ../common/services_rt.sh $P
ip netns exec $PC2 ip addr add 10.0.0.2/8 brd + dev enp3s0; ip netns exec $PC2 ip route add default via 10.0.0.1
mkdir -p stress; : > stress/monitor_big.txt; : > stress/monitor_small.txt
mon(){ # mon <файл> <тривалість>: кожні 30 с: CPU/пам'ять та відгук роутера
  local f=$1 dur=$2 t=0
  while [ $t -lt $dur ]; do sleep 30; t=$((t+30))
    echo "=== t=${t} c ===" >> $f
    top -bn1 | sed -n '3p;4p' | tr -s ' ' >> $f
    echo -n "ping роутера з PC1: " >> $f; ip netns exec $PC1 ping -c 3 -W 2 192.168.1.1 | tail -1 >> $f
    echo -n "HTTP роутера з PC1 (curl): " >> $f; ip netns exec $PC1 curl -s -o /dev/null -m 5 -w "код %{http_code}, %{time_total} c\n" http://192.168.1.1/ >> $f
  done; }
run(){ # run <ім'я> <тривалість> <параметри iperf-клієнта>
  local n=$1 dur=$2; shift 2
  ( ip netns exec $PC1 iperf -s -u > stress/${n}_server.txt 2>&1 & ); sleep 1
  mon stress/monitor_$n.txt $dur &
  M=$!
  { echo "# iperf -c 10.0.0.1 -i 1 -t $dur $@"; date '+# старт: %F %T'
    ip netns exec $PC2 iperf -c 10.0.0.1 -i 1 -t $dur "$@" ; date '+# завершення: %F %T'; } > stress/${n}_client.txt 2>&1
  wait $M; pkill -f "iperf -s"; sleep 2; }
run big 500 -b 70G -l 65000 -u
run small 360 -b 3G -l 1000 -u
echo FINISHED > stress/done.flag
