#!/bin/bash
# Лабораторна №8, частина 1. Python + subprocess + re: клієнт iperf3, парсер, перевірка Transfer і Bitrate
cd "$(dirname "$0")"; source ../common/lib.sh
P=l8; PC1=${P}pc1; PC2=${P}pc2
../common/topo.sh up $P
ip netns exec $PC2 ip addr add 10.0.0.2/8 brd + dev enp3s0
rm -f shots/*.txt
srv(){ ( ip netns exec $PC1 iperf3 -s > /tmp/l8_iperf3_srv.txt 2>&1 & ); for i in $(seq 40); do ip netns exec $PC1 ss -lnH 2>/dev/null | grep -q ':5201' && break; sleep 0.25; done; }
srvstop(){ pkill iperf3; for i in $(seq 40); do ip netns exec $PC1 ss -lnH 2>/dev/null | grep -q ':5201' || break; sleep 0.25; done; }
{ echo "#title: Середовище: версії Python, iperf3, адреси вузлів"
  echo '$ python3 --version'; python3 --version
  echo '$ iperf3 --version | head -1'; iperf3 --version | head -1
  echo '[PC1 - сервер]$ ifconfig enp3s0 | grep "inet "'; ip netns exec $PC1 ifconfig enp3s0 | grep 'inet '
  echo '[PC2 - клієнт]$ ifconfig enp3s0 | grep "inet "'; ip netns exec $PC2 ifconfig enp3s0 | grep 'inet '
  echo '[PC2]$ ping -c 2 10.0.0.1'; ip netns exec $PC2 ping -c 2 10.0.0.1 | grep -E 'bytes from|transmitted'
} | tee shots/01_env.txt >/dev/null
{ echo "#title: Модуль re: основні функції (python3 re_demo.py)"
  echo '$ cat re_demo.py'; cat re_demo.py; echo; echo '$ python3 re_demo.py'; python3 re_demo.py
} | tee shots/02_re.txt >/dev/null

srv
{ echo "#title: Ручний тест: iperf3-сервер і клієнт (iperf3 -c 10.0.0.1 -i 1 -t 10)"
  echo '[PC1]$ iperf3 -s   (запущено вручну в окремому терміналі)'
  echo '[PC2]$ iperf3 -c 10.0.0.1 -i 1 -t 10'; ip netns exec $PC2 iperf3 -c 10.0.0.1 -i 1 -t 10
} | tee shots/03_manual.txt >/dev/null
{ echo "#title: Вивід iperf3-сервера на PC1"
  echo '[PC1]$ iperf3 -s'; sed -n '1,12p' /tmp/l8_iperf3_srv.txt; echo '...'
} | tee shots/04_server.txt >/dev/null

{ echo "#title: Автоматизований тест, позитивний кейс: python3 iperf_client.py 10.0.0.1"
  echo '[PC2]$ python3 iperf_client.py 10.0.0.1'; ip netns exec $PC2 python3 iperf_client.py 10.0.0.1; echo "[код завершення: $?]"
} | tee shots/05_pass.txt >/dev/null

{ echo "#title: Автоматизований тест, негативний кейс 1: пропускна здатність нижча за норму (клієнт обмежено -b 10M)"
  echo '[PC2]$ python3 iperf_client.py 10.0.0.1 -t 5 -b 10M'; ip netns exec $PC2 python3 iperf_client.py 10.0.0.1 -t 5 -b 10M; echo "[код завершення: $?]"
} | tee shots/06_fail_bitrate.txt >/dev/null

srvstop; sleep 0.5
{ echo "#title: Автоматизований тест, негативний кейс 2: сервер не запущено (помилка підключення)"
  echo '[PC2]$ python3 iperf_client.py 10.0.0.1'; ip netns exec $PC2 python3 iperf_client.py 10.0.0.1; echo "[код завершення: $?]"
} | tee shots/07_fail_connect.txt >/dev/null

{ echo "#title: Модульні тести парсера: pytest -v test_parser_unit.py"
  echo '$ pytest -v test_parser_unit.py'; python3 -m pytest -v test_parser_unit.py -p no:cacheprovider 2>&1 | grep -v '^$'
} | tee shots/08_unit.txt >/dev/null
echo DONE
