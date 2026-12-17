#!/bin/bash
# Лабораторна №5. Транспортний рівень: TCP та UDP, iperf, тестування навантаження
cd "$(dirname "$0")"; source ../common/lib.sh
P=l5; PC1=${P}pc1; PC2=${P}pc2
../common/topo.sh up $P
ip netns exec $PC2 ip addr add 10.0.0.2/8 brd + dev enp3s0
rm -f pcap/*.pcap shots/*.txt
ts(){ tshark -r pcap/$1.pcap -t r "${@:2}" 2>/dev/null; }
cap(){ ip netns exec $PC1 tcpdump -i enp3s0 -n -U "${@:2}" -w pcap/$1.pcap >/dev/null 2>&1 & echo $! > /tmp/l5cap; }
srv(){ # srv <логфайл> [опції iperf]: запуск iperf-сервера на PC1 і очікування готовності
  local log=$1; shift; ( ip netns exec $PC1 iperf -s "$@" > $log 2>&1 & )
  for i in $(seq 40); do ip netns exec $PC1 ss -lnH 2>/dev/null | grep -q ':5001' && break; sleep 0.25; done; }
srvstop(){ pkill -f "iperf -s"; for i in $(seq 40); do ip netns exec $PC1 ss -lnH 2>/dev/null | grep -q ':5001' || break; sleep 0.25; done; }
capstop(){ sleep 1; kill $(cat /tmp/l5cap) 2>/dev/null; wait 2>/dev/null; }
{ echo "#title: Крок 1. Встановлення iperf та адреси вузлів"
  echo '$ sudo apt install iperf'; echo '$ iperf --version'; iperf --version 2>&1 | head -1
  echo '[PC1 - сервер]$ ifconfig enp3s0 | grep inet'; ip netns exec $PC1 ifconfig enp3s0 | grep 'inet '
  echo '[PC2 - клієнт]$ ifconfig enp3s0 | grep inet'; ip netns exec $PC2 ifconfig enp3s0 | grep 'inet '
  echo '[PC2]$ ping -c 2 10.0.0.1'; ip netns exec $PC2 ping -c 2 10.0.0.1 | grep -E 'bytes from|transmitted'
} | tee shots/01_setup.txt >/dev/null

# ---------------- TCP ----------------
srv /tmp/l5_srv_tcp.txt
cap tcp_start -c 40 -s 128; sleep 1
{ echo "#title: Крок 3. TCP: клієнт PC2 -> сервер PC1  (iperf -c 10.0.0.1 -i 1)"
  echo '[PC2]$ iperf -c 10.0.0.1 -i 1'; ip netns exec $PC2 iperf -c 10.0.0.1 -i 1
} | tee shots/02_tcp_client.txt >/dev/null
capstop; sleep 1
{ echo "#title: Крок 3. TCP: вивід iperf-сервера на PC1 (iperf -s)"
  echo '[PC1]$ iperf -s'; cat /tmp/l5_srv_tcp.txt
} | tee shots/03_tcp_server.txt >/dev/null
srvstop
{ echo "#title: Крок 4. Wireshark/tshark: TCP, триходове рукостискання (SYN, SYN-ACK, ACK)"
  echo '$ tshark -r tcp_start.pcap -Y "tcp" -t r   (перші 12 пакетів)'; ts tcp_start -Y tcp | head -12
} | tee shots/04_tcp_handshake.txt >/dev/null
{ echo "#title: Заголовок TCP у пакеті SYN (поля TCP segment)"
  echo '$ tshark -r tcp_start.pcap -Y "tcp.flags.syn==1 && tcp.flags.ack==0" -V   (скорочено)'
  ts tcp_start -Y 'tcp.flags.syn==1 && tcp.flags.ack==0' -V | grep -E "Transmission Control|Source Port|Destination Port|Sequence Number \(raw\)|Header Length|Flags: |Window:|\.\.\.\. \.\.\.\. \.\.\.1|\.\.\.\. \.\.\.\. \.\.1\.|Maximum segment|Window scale|SACK permitted|Internet Protocol|Source Address|Destination Address|Time to Live|Protocol: TCP" | sed 's/^ *//' | head -22
} | tee shots/05_tcp_syn.txt >/dev/null

# завершення з'єднання (FIN) - окреме захоплення прапорців
srv /dev/null
cap tcp_flags -s 128; sleep 1
ip netns exec $PC2 iperf -c 10.0.0.1 -n 100K > /dev/null 2>&1; capstop; srvstop
{ echo "#title: Wireshark/tshark: повний життєвий цикл TCP-з'єднання (iperf -c 10.0.0.1 -n 100K)"
  echo '$ tshark -r tcp_flags.pcap -Y "tcp.flags.syn==1 || tcp.flags.fin==1 || tcp.flags.reset==1 || frame.number<=3" -t r'
  ts tcp_flags -Y 'tcp.flags.syn==1 || tcp.flags.fin==1 || tcp.flags.reset==1 || frame.number<=3'
  echo '$ tshark -r tcp_flags.pcap -Y tcp | tail -4   (завершення: FIN-ACK в обидва боки)'; ts tcp_flags -Y tcp | tail -4
} | tee shots/06_tcp_fin.txt >/dev/null

# ---------------- UDP ----------------
srv /tmp/l5_srv_udp.txt -u
cap udp_test -s 128; sleep 1
{ echo "#title: Крок 5-6. UDP: клієнт PC2 -> UDP-сервер PC1  (iperf -c 10.0.0.1 -u)"
  echo '[PC1]$ iperf -s -u   (запущено у другому терміналі)'
  echo '[PC2]$ iperf -c 10.0.0.1 -u'; ip netns exec $PC2 iperf -c 10.0.0.1 -u
} | tee shots/07_udp_client.txt >/dev/null
capstop; sleep 1
{ echo "#title: Крок 5. UDP: вивід iperf-сервера на PC1 (iperf -s -u)"
  echo '[PC1]$ iperf -s -u'; cat /tmp/l5_srv_udp.txt
} | tee shots/08_udp_server.txt >/dev/null
srvstop
{ echo "#title: Крок 7. Wireshark/tshark: протокол UDP"
  echo '$ tshark -r udp_test.pcap -Y "udp" -t r   (перші 8 пакетів)'; ts udp_test -Y udp | head -8
  echo; echo '$ tshark -r udp_test.pcap -Y "udp" | wc -l'; echo "$(ts udp_test -Y udp | wc -l) UDP-пакетів"
  echo; echo '$ tshark -r udp_test.pcap -Y "frame.number==2" -V   (заголовок UDP)'
  ts udp_test -Y 'frame.number==2' -V | grep -E "User Datagram|Source Port|Destination Port|Length|Checksum:" | sed 's/^ *//' | head -6
} | tee shots/09_udp_wireshark.txt >/dev/null

# ---------------- MTBF ----------------
srv /dev/null
rm -f mtbf/tcp_*.txt mtbf/*.png
{ echo "#title: MTBF-тест (TCP, 30 с): запуск bash-скрипта ./bashTCP 10.0.0.1 pc2"
  echo '$ sudo chmod +x ./bashTCP'; echo '$ cat bashTCP'; cat mtbf/bashTCP
  echo; echo '$ ./bashTCP 10.0.0.1 pc2'
  ( cd mtbf && ip netns exec $PC2 ./bashTCP 10.0.0.1 pc2 )
} | tee shots/10_mtbf_run.txt >/dev/null
# другий "пристрій" для порівняння: той самий канал з обмеженням швидкості tc (tbf)
ip netns exec $PC2 tc qdisc add dev enp3s0 root tbf rate 2gbit burst 256kb latency 50ms || echo TC_ADD_FAILED
( cd mtbf && ip netns exec $PC2 ./bashTCP 10.0.0.1 pc2_tc2gbit > /dev/null )
ip netns exec $PC2 tc qdisc del dev enp3s0 root || echo TC_DEL_FAILED; srvstop
( cd mtbf && gnuplot plotTCP.gpi 2>&1 | head -5 )
{ echo "#title: Результати MTBF-тесту: вміст tcp_pc2.txt (скорочено) та статистика"
  echo '$ head -14 tcp_pc2.txt'; head -14 mtbf/tcp_pc2.txt | cut -c1-100; echo '...'; echo '$ tail -3 tcp_pc2.txt'; tail -3 mtbf/tcp_pc2.txt
  echo; echo '$ ./plotTCP.gpi   ->  mtbf_tcp.png'; ls -la mtbf/*.png | awk '{print $5, $9}'
  echo; echo "Статистика інтервалів tcp_pc2.txt (Gbit/s):"
  awk '/ sec / && !/0.0-30.0/ {for(i=1;i<=NF;i++) if($i ~ /bits\/sec/) {v=$(i-1); u=$i; if(u ~ /^M/) v/=1000; s+=v; n++; if(min==""||v<min)min=v; if(v>max)max=v}} END{printf "інтервалів: %d, середнє: %.2f, мін: %.2f, макс: %.2f\n",n,s/n,min,max}' mtbf/tcp_pc2.txt
  echo "Статистика інтервалів tcp_pc2_tc2gbit.txt (Gbit/s):"
  awk '/ sec / && !/0.0-30.0/ {for(i=1;i<=NF;i++) if($i ~ /bits\/sec/) {v=$(i-1); u=$i; if(u ~ /^M/) v/=1000; s+=v; n++; if(min==""||v<min)min=v; if(v>max)max=v}} END{printf "інтервалів: %d, середнє: %.2f, мін: %.2f, макс: %.2f\n",n,s/n,min,max}' mtbf/tcp_pc2_tc2gbit.txt
} | tee shots/11_mtbf_results.txt >/dev/null
echo DONE
