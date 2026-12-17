#!/bin/bash
# Лабораторна №2. Налаштування мережного оточення та тестування протоколу ARP
cd "$(dirname "$0")"; source ../common/lib.sh
P=l2; PC1=${P}pc1; PC2=${P}pc2
../common/topo.sh up $P
# адреси двох вузлів (одна підмережа 192.168.10.0/24, інтерфейс enp3s0 як у методичці)
ip netns exec $PC1 ip addr flush dev enp3s0; ip netns exec $PC1 ip addr flush dev wlp2s0
ip netns exec $PC1 ip addr add 192.168.10.1/24 brd + dev enp3s0
ip netns exec $PC2 ip addr add 192.168.10.2/24 brd + dev enp3s0
rm -f pcap/*.pcap shots/*.txt
MAC1=$(ip netns exec $PC1 cat /sys/class/net/enp3s0/address); MAC2=$(ip netns exec $PC2 cat /sys/class/net/enp3s0/address)
IP2=192.168.10.2
ts(){ tshark -r pcap/$1.pcap -t r "${@:2}" 2>/dev/null; }
cap(){ ip netns exec $PC1 tcpdump -i enp3s0 -n -U -w pcap/$1.pcap >/dev/null 2>&1 & echo $! > /tmp/l2cap; sleep 1; }
capstop(){ sleep 1; kill $(cat /tmp/l2cap) 2>/dev/null; wait 2>/dev/null; }
P1(){ echo "[PC1]\$ $*"; ip netns exec $PC1 "$@" 2>&1; }
P2(){ echo "[PC2]\$ $*"; ip netns exec $PC2 "$@" 2>&1; }
P1g(){ local pat=$1; shift; echo "[PC1]\$ $*"; ip netns exec $PC1 "$@" 2>&1 | grep -E "$pat"; }
P2g(){ local pat=$1; shift; echo "[PC2]\$ $*"; ip netns exec $PC2 "$@" 2>&1 | grep -E "$pat"; }

{ echo "#title: Інструменти: аналізатор трафіку Wireshark (tshark), ping, arp"
  echo '$ tshark --version | head -1'; tshark --version 2>/dev/null | head -1
  echo '$ ping -V'; ping -V; echo '$ arp -V'; arp -V 2>&1 | head -1
} | tee shots/000_tools.txt >/dev/null
{ echo "#title: Стенд: адреси та MAC-адреси вузлів PC1 і PC2"
  P1g 'flags|inet |ether' ifconfig enp3s0
  P2g 'flags|inet |ether' ifconfig enp3s0
  P1g 'bytes from|transmitted' ping -c 2 $IP2
} | tee shots/00_stand.txt >/dev/null

# ---------- Базове завдання ----------
ip netns exec $PC1 ip neigh flush all
cap base
{ echo "#title: Базове завдання: очищення ARP-таблиці, ping PC2"
  echo '[PC1]$ sudo arp -d '$IP2' ; arp -a'; ip netns exec $PC1 arp -d $IP2 2>&1; ip netns exec $PC1 arp -an; echo "(таблиця порожня)"
  P1 ping -c 3 $IP2
  echo '[PC1]$ arp -a'; ip netns exec $PC1 arp -an
} | tee shots/01_base.txt >/dev/null
capstop
{ echo "#title: Wireshark/tshark: ARP-запит і ARP-відповідь, далі ICMP (фільтр arp || icmp)"
  echo '$ tshark -r base.pcap -Y "arp || icmp" -t r'; ts base -Y 'arp || icmp'
} | tee shots/02_base_pcap.txt >/dev/null

# ---------- TC-ARP-01 ----------
ip netns exec $PC1 ip neigh flush all; cap tc01
{ echo "#title: TC-ARP-01. Отримання MAC-адреси за відомою IP-адресою"
  echo '[PC1]$ arp -an   (запису PC2 немає)'; ip netns exec $PC1 arp -an; echo "(таблиця порожня)"
  P1g 'bytes from|transmitted' ping -c 3 $IP2
  echo '[PC1]$ arp -an'; ip netns exec $PC1 arp -an
  echo "Реальний MAC PC2 (ip link на PC2): $MAC2"
  echo "MAC у ARP-таблиці PC1:            $(ip netns exec $PC1 ip neigh show $IP2 | awk '{print $5}')"
} | tee shots/03_tc01.txt >/dev/null
capstop
{ echo "#title: TC-ARP-01. Wireshark/tshark: Request (broadcast) і Reply (unicast)"
  echo '$ tshark -r tc01.pcap -Y arp -t r'; ts tc01 -Y arp
  echo '$ tshark -r tc01.pcap -Y "arp.opcode==2" -V   (скорочено)'
  ts tc01 -Y 'arp.opcode==2' -V | grep -E "Ethernet II|Opcode|Sender MAC|Sender IP|Target MAC|Target IP|Hardware type|Protocol type" | sed 's/^ *//'
} | tee shots/04_tc01_pcap.txt >/dev/null

# ---------- TC-ARP-02 ----------
ip netns exec $PC1 ip neigh flush all; cap tc02
{ echo "#title: TC-ARP-02. Оновлення ARP-таблиці при отриманні ARP Reply"
  echo '[PC1]$ ip neigh   (порожньо)'; ip netns exec $PC1 ip neigh
  P1g 'transmitted' ping -c 1 $IP2
  echo '[PC1]$ ip neigh show '$IP2'   (після ARP Reply)'; ip netns exec $PC1 ip neigh show $IP2
  P1 arp -d $IP2; echo '[PC1]$ ip neigh show '$IP2; ip netns exec $PC1 ip neigh show $IP2; echo "(запис видалено)"
  P1g 'transmitted' ping -c 1 $IP2
  echo '[PC1]$ ip neigh show '$IP2'   (запис створено знову)'; ip netns exec $PC1 ip neigh show $IP2
  echo "--- змінюємо MAC PC2: ip link set dev enp3s0 address 02:aa:bb:cc:dd:02 ---"
  ip netns exec $PC2 ip link set dev enp3s0 address 02:aa:bb:cc:dd:02
  echo '[PC1]$ ip neigh show '$IP2'   (до оновлення - старий MAC)'; ip netns exec $PC1 ip neigh show $IP2
  echo "[PC2]\$ arping -A -c 1 -I enp3s0 $IP2   (PC2 розсилає ARP Reply зі своєю новою MAC-адресою)"; ip netns exec $PC2 arping -A -c 1 -I enp3s0 $IP2 2>&1 | grep -E 'Sent|Received'; sleep 0.5
  echo '[PC1]$ ip neigh show '$IP2'   (після ARP Reply - новий MAC)'; ip netns exec $PC1 ip neigh show $IP2
} | tee shots/05_tc02.txt >/dev/null
capstop
ip netns exec $PC2 ip link set dev enp3s0 address $MAC2
{ echo "#title: TC-ARP-02. Wireshark/tshark: ARP-обмін під час тесту"
  echo '$ tshark -r tc02.pcap -Y arp -t r'; ts tc02 -Y arp
} | tee shots/06_tc02_pcap.txt >/dev/null

# ---------- TC-ARP-03 (варіант 3) ----------
ip netns exec $PC1 ip neigh flush all; ip netns exec $PC2 ip neigh flush all; cap tc03
{ echo "#title: TC-ARP-03 (варіант 3). Статичний запис у ARP-таблиці та ping PC2"
  P1 arp -an; echo "(таблиця порожня)"
  P1 arp -s $IP2 $MAC2
  P1 arp -an
  P1 ip neigh show $IP2
  P1 ping -c 3 $IP2
} | tee shots/07_tc03.txt >/dev/null
capstop
{ echo "#title: TC-ARP-03. Wireshark/tshark: ARP Request від PC1 відсутні, ICMP йде одразу"
  echo '$ tshark -r tc03.pcap -Y "arp || icmp" -t r'; ts tc03 -Y 'arp || icmp'
  echo; echo "ARP-запитів від PC1 ($MAC1): $(ts tc03 -Y "arp.opcode==1 && eth.src==$MAC1" | wc -l)"
  echo "ARP-запитів від PC2 ($MAC2): $(ts tc03 -Y "arp.opcode==1 && eth.src==$MAC2" | wc -l)   (PC2 не має запису про PC1)"
} | tee shots/08_tc03_pcap.txt >/dev/null
ip netns exec $PC1 arp -d $IP2; ip netns exec $PC1 arp -s $IP2 00:11:22:33:44:55; cap tc03b
{ echo "#title: TC-ARP-03 (негативна перевірка). Статичний запис з хибним MAC"
  P1 arp -an
  P1 ping -c 3 -W 1 $IP2
} | tee shots/09_tc03_neg.txt >/dev/null
capstop
{ echo "#title: TC-ARP-03. Wireshark/tshark: кадри йдуть на хибну MAC-адресу, відповіді немає"
  echo '$ tshark -r tc03b.pcap -t r'; ts tc03b -Y 'icmp || arp'
} | tee shots/10_tc03_neg_pcap.txt >/dev/null
ip netns exec $PC1 arp -d $IP2; cap tc03c
{ echo "#title: TC-ARP-03. Видалення статичного запису: ARP знову працює"
  P1 arp -an; echo "(запису немає)"
  P1g 'transmitted' ping -c 1 $IP2
  P1 arp -an
} | tee shots/11_tc03_restore.txt >/dev/null
capstop
{ echo "#title: TC-ARP-03. Wireshark/tshark: після видалення запису знову ARP Request/Reply"
  echo '$ tshark -r tc03c.pcap -Y "arp || icmp" -t r'; ts tc03c -Y 'arp || icmp'
} | tee shots/12_tc03_restore_pcap.txt >/dev/null

# ---------- TC-ARP-04: неіснуюча IP ----------
ip netns exec $PC1 ip neigh flush all; cap tc04
{ echo "#title: TC-ARP-04. ARP-запит для неіснуючої IP-адреси 192.168.10.222"
  P1 ping -c 3 -W 2 192.168.10.222
  echo '[PC1]$ ip neigh show 192.168.10.222'; ip netns exec $PC1 ip neigh show 192.168.10.222
} | tee shots/13_tc04.txt >/dev/null
capstop
{ echo "#title: TC-ARP-04. Wireshark/tshark: повторні ARP Request без відповіді"
  echo '$ tshark -r tc04.pcap -Y arp -t r'; ts tc04 -Y arp
} | tee shots/14_tc04_pcap.txt >/dev/null

# ---------- TC-ARP-05: формат кадру ----------
ip netns exec $PC1 ip neigh flush all; cap tc05; ip netns exec $PC1 ping -c 1 $IP2 >/dev/null; capstop
{ echo "#title: TC-ARP-05. Байти ARP-кадрів (tshark -XX) та розбір полів"
  echo '$ tshark -r tc05.pcap -Y arp -x'; tshark -r pcap/tc05.pcap -Y arp -x 2>/dev/null | grep -E '^[0-9a-f]{4}  |^Frame' | cut -c1-76
} | tee shots/15_tc05.txt >/dev/null
tshark -r pcap/tc05.pcap -Y arp -x 2>/dev/null | grep -E '^0000' > /tmp/l2hex.txt
echo "$MAC1 $MAC2" > facts.txt
echo DONE
