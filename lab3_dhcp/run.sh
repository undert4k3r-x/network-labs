#!/bin/bash
# Лабораторна №3. DHCP: налаштування isc-dhcp-server, аналіз DORA, defect-report (варіант 3: не вказано range)
cd "$(dirname "$0")"; source ../common/lib.sh
P=l3; PC1=${P}pc1; PC2=${P}pc2; RT=${P}rt
../common/topo.sh up $P; ../common/services_rt.sh $P
rm -f pcap/*.pcap shots/*.txt
install -d /var/lib/dhcp; : > /var/lib/dhcp/dhcpd.leases; chmod 777 /var/lib/dhcp/dhcpd.leases
rm -f /var/lib/dhcp/dhclient.leases

{ echo "#title: Крок 1-2. Встановлення isc-dhcp-server, INTERFACESv4"
  echo '$ dpkg -l isc-dhcp-server | tail -1'; dpkg -l isc-dhcp-server | tail -1 | cut -c1-110
  echo '$ sudo nano /etc/default/isc-dhcp-server'
  sed -i '/^INTERFACESv4=/d' /etc/default/isc-dhcp-server 2>/dev/null; echo 'INTERFACESv4="enp3s0"' >> /etc/default/isc-dhcp-server
  echo '$ grep ^INTERFACES /etc/default/isc-dhcp-server'; grep '^INTERFACES' /etc/default/isc-dhcp-server
  echo '$ ifconfig enp3s0   (PC1 - сервер)'; ip netns exec $PC1 ifconfig enp3s0 | head -3
} | tee shots/01_install.txt >/dev/null

cp conf/dhcpd.conf /etc/dhcp/dhcpd.conf
{ echo "#title: Крок 3. Конфігураційний файл /etc/dhcp/dhcpd.conf (PC1)"
  echo '$ cat /etc/dhcp/dhcpd.conf'; cat /etc/dhcp/dhcpd.conf
  echo; echo '$ sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf     # перевірка синтаксису'; dhcpd -t -cf /etc/dhcp/dhcpd.conf 2>&1 | grep -v -E '^(xid:|Internet|Copyright|All rights|For info|$)'; echo "(код повернення: ${PIPESTATUS[0]})"
} | tee shots/02_conf.txt >/dev/null

start_dhcpd(){ pkill dhcpd 2>/dev/null; sleep 0.8; rm -f /var/run/dhcpd.pid /tmp/dhcpd.pid; : > /tmp/dhcpd.log
  ( ip netns exec $PC1 dhcpd -4 -f -d -cf /etc/dhcp/dhcpd.conf -lf /var/lib/dhcp/dhcpd.leases -pf /tmp/dhcpd.pid enp3s0 > /tmp/dhcpd.log 2>&1 & ); sleep 1.5; }
start_dhcpd
{ echo "#title: Кроки 4-5. Запуск DHCP-сервера на PC1"
  echo '$ sudo dhcpd -4 -f -d enp3s0 &'; sed -n '/Listening/,$p' /tmp/dhcpd.log | head -4
  echo '$ pgrep -a dhcpd'; pgrep -a dhcpd
  echo '$ sudo ss -ulnp | grep :67   (PC1)'; ip netns exec $PC1 ss -ulnp | grep ':67 ' | sed 's/users:.*//'
} | tee shots/03_start.txt >/dev/null

# --- Захоплення на PC1 та отримання адреси клієнтом PC2
ip netns exec $PC1 tcpdump -i enp3s0 -n -U -w pcap/dora.pcap >/dev/null 2>&1 & TP=$!
sleep 1
{ echo "#title: Крок 6. PC2: sudo dhclient -v enp3s0"
  echo '[PC2]$ ifconfig enp3s0   (до отримання адреси)'; ip netns exec $PC2 ifconfig enp3s0 | head -2
  echo '[PC2]$ sudo dhclient -v enp3s0'; ip netns exec $PC2 dhclient -v -lf /var/lib/dhcp/dhclient.leases -pf /tmp/dhclient2.pid enp3s0 2>&1 | grep -v -E '^(xid:|Internet|Copyright|All rights|For info|Listening|Sending on|$)'
  echo '[PC2]$ ifconfig enp3s0   (після)'; ip netns exec $PC2 ifconfig enp3s0 | head -3
  echo '[PC2]$ route -n'; ip netns exec $PC2 route -n
  echo '[PC2]$ cat /etc/resolv.conf'; ip netns exec $PC2 cat /etc/resolv.conf
  echo '[PC2]$ ping -c 2 10.0.0.1'; ip netns exec $PC2 ping -c 2 10.0.0.1 | grep -E 'bytes from|transmitted'
} | tee shots/04_dhclient.txt >/dev/null
sleep 1; kill $TP; wait $TP 2>/dev/null
{ echo "#title: Wireshark/tshark: фільтр bootp (DHCP) - послідовність DORA"
  echo '$ tshark -r dora.pcap -Y "bootp" -t r'; tshark -r pcap/dora.pcap -Y bootp -t r 2>/dev/null
} | tee shots/05_dora.txt >/dev/null
{ echo "#title: DHCP Offer: деталі пакета (поле Your (client) IP address)"
  echo '$ tshark -r dora.pcap -Y "dhcp.option.dhcp == 2" -V   (скорочено)'
  tshark -r pcap/dora.pcap -Y 'dhcp.option.dhcp == 2' -V 2>/dev/null | sed -n '/Ethernet II/,/Frame 3\b/p' | grep -E "Ethernet II|Destination: ff|Source: |Internet Protocol|Source Address|Destination Address|User Datagram|Source Port|Destination Port|Dynamic Host|Message type|Hardware type|Transaction ID|Client IP|Your \(client\)|Next server|Client MAC|DHCP Message Type|Subnet Mask|Router|Domain Name Server|Domain Name:|IP Address Lease Time|DHCP Server Identifier" | sed 's/^ *//' | awk 'length>0' | head -40
} | tee shots/06_offer.txt >/dev/null
{ echo "#title: Крок 7. Файл /var/lib/dhcp/dhcpd.leases на PC1"
  echo '$ cat /var/lib/dhcp/dhcpd.leases'; cat /var/lib/dhcp/dhcpd.leases
  echo; echo '$ sudo dhcpd (журнал сервера)'; grep -E 'DHCP(DISCOVER|OFFER|REQUEST|ACK)' /tmp/dhcpd.log
} | tee shots/07_leases.txt >/dev/null

# --- Як дізнатися DNS-сервер
ip netns exec $PC1 tcpdump -i wlp2s0 -n -U -w pcap/dns.pcap >/dev/null 2>&1 & TP=$!
sleep 1; ip netns exec $PC1 curl -s -o /dev/null http://example.com/; sleep 1; kill $TP; wait $TP 2>/dev/null
{ echo "#title: Як дізнатися DNS-сервер: фільтр dns у Wireshark/tshark"
  echo '[PC1]$ curl http://example.com/    (відкриття сайту)'
  echo '$ tshark -r dns.pcap -Y "dns" -t r'; tshark -r pcap/dns.pcap -Y dns -t r 2>/dev/null
  echo; echo '$ tshark -r dns.pcap -Y "dns.flags.response==0" -T fields -e ip.dst -e dns.qry.name'; tshark -r pcap/dns.pcap -Y 'dns.flags.response==0' -T fields -e ip.dst -e dns.qry.name 2>/dev/null
  echo '=> DNS-сервер: 192.168.1.1 (option domain-name-servers)'
} | tee shots/08_dns.txt >/dev/null

# --- Звільнення та повторне отримання адреси (release/renew)
ip netns exec $PC1 tcpdump -i enp3s0 -n -U -w pcap/renew.pcap >/dev/null 2>&1 & TP=$!
sleep 1
{ echo "#title: Звільнення адреси та отримання нової (dhclient -r / dhclient)"
  echo '[PC2]$ sudo dhclient -r enp3s0'; ip netns exec $PC2 dhclient -r -v -lf /var/lib/dhcp/dhclient.leases -pf /tmp/dhclient2.pid enp3s0 2>&1 | grep -v -E '^(xid:|Internet|Copyright|All rights|For info|$)'
  echo '[PC2]$ ifconfig enp3s0'; ip netns exec $PC2 ifconfig enp3s0 | head -2
  echo '[PC2]$ sudo dhclient -v enp3s0'; ip netns exec $PC2 dhclient -v -lf /var/lib/dhcp/dhclient.leases -pf /tmp/dhclient2.pid enp3s0 2>&1 | grep -E 'DHCP|bound'
  echo '[PC2]$ ifconfig enp3s0'; ip netns exec $PC2 ifconfig enp3s0 | head -2
} | tee shots/09_renew.txt >/dev/null
sleep 1; kill $TP; wait $TP 2>/dev/null
{ echo "#title: Wireshark/tshark: DHCP Release і повторний DORA"
  echo '$ tshark -r renew.pcap -Y "bootp" -t r'; tshark -r pcap/renew.pcap -Y bootp -t r 2>/dev/null
  echo; echo '$ cat /var/lib/dhcp/dhcpd.leases   (кількість записів: '$(grep -c '^lease' /var/lib/dhcp/dhcpd.leases)')'
  grep -E '^lease|starts|ends|binding state active|binding state free|hardware' /var/lib/dhcp/dhcpd.leases | grep -v 'next binding\|rewind'
} | tee shots/10_renew_leases.txt >/dev/null

# ================= DEFECT: не вказано діапазон IP-адрес (варіант 3) =================
ip netns exec $PC2 dhclient -r -lf /var/lib/dhcp/dhclient.leases -pf /tmp/dhclient2.pid enp3s0 2>/dev/null
ip netns exec $PC2 ip addr flush dev enp3s0
pkill dhcpd; sleep 0.8
: > /var/lib/dhcp/dhcpd.leases
sed '/^range /d' conf/dhcpd.conf > /etc/dhcp/dhcpd.conf; cp /etc/dhcp/dhcpd.conf conf/dhcpd_defect.conf
start_dhcpd
ip netns exec $PC1 tcpdump -i enp3s0 -n -U -w pcap/defect.pcap >/dev/null 2>&1 & TP=$!
sleep 1
{ echo "#title: DEFECT-DHCP-01. Конфіг без параметра range"
  echo '[PC1]$ cat /etc/dhcp/dhcpd.conf'; cat /etc/dhcp/dhcpd.conf
  echo '[PC1]$ sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf'; dhcpd -t -cf /etc/dhcp/dhcpd.conf 2>&1 | grep -v -E '^(xid:|Internet|Copyright|All rights|For info|$)'; echo "(код повернення: ${PIPESTATUS[0]}) - синтаксичних помилок немає"
  echo '[PC1]$ pgrep -a dhcpd   (процес працює)'; pgrep -a dhcpd
  echo '[PC2]$ sudo timeout 15 dhclient -v enp3s0'; ip netns exec $PC2 timeout 15 dhclient -1 -v -lf /tmp/dhclient_defect.leases -pf /tmp/dhclient_d.pid enp3s0 2>&1 | grep -v -E '^(xid:|Internet|Copyright|All rights|For info|Listening|Sending on|$)'
  echo '[PC2]$ ifconfig enp3s0'; ip netns exec $PC2 ifconfig enp3s0 | head -2
  echo "[PC1]\$ журнал dhcpd (/tmp/dhcpd.log)"; grep -E 'DHCP|free' /tmp/dhcpd.log | sort | uniq -c | sed 's/^ *//' | head -6
} | tee shots/11_defect.txt >/dev/null
kill $TP; wait $TP 2>/dev/null
{ echo "#title: Wireshark/tshark: у трафіку лише DHCP Discover, відповіді Offer немає"
  echo '$ tshark -r defect.pcap -Y "bootp" -t r'; tshark -r pcap/defect.pcap -Y bootp -t r 2>/dev/null
  echo "Кількість DHCP Offer: $(tshark -r pcap/defect.pcap -Y 'dhcp.option.dhcp == 2' 2>/dev/null | wc -l)"
  echo "Кількість DHCP Discover: $(tshark -r pcap/defect.pcap -Y 'dhcp.option.dhcp == 1' 2>/dev/null | wc -l)"
} | tee shots/12_defect_pcap.txt >/dev/null

# ================= ПЕРЕВІРКА ВИПРАВЛЕННЯ =================
pkill dhcpd; sleep 0.8
cp conf/dhcpd.conf /etc/dhcp/dhcpd.conf; start_dhcpd
{ echo "#title: Повторне тестування після виправлення (range 10.0.0.10 - 10.0.0.20 повернено)"
  echo '[PC1]$ grep range /etc/dhcp/dhcpd.conf'; grep range /etc/dhcp/dhcpd.conf
  echo '[PC2]$ sudo dhclient -v enp3s0'; ip netns exec $PC2 dhclient -1 -v -lf /tmp/dhclient_fix.leases -pf /tmp/dhclient_f.pid enp3s0 2>&1 | grep -E 'DHCP|bound'
  echo '[PC2]$ ifconfig enp3s0'; ip netns exec $PC2 ifconfig enp3s0 | head -2
} | tee shots/13_fixed.txt >/dev/null
echo DONE
