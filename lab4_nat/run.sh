#!/bin/bash
# Лабораторна №4. NAT (iptables MASQUERADE) та troubleshooting мережі
cd "$(dirname "$0")"; source ../common/lib.sh
P=l4; PC1=${P}pc1; PC2=${P}pc2; RT=${P}rt
../common/topo.sh up $P; ../common/services_rt.sh $P
rm -f pcap/*.pcap shots/*.txt; install -d /var/lib/dhcp; : > /var/lib/dhcp/dhcpd.leases
pkill dhcpd 2>/dev/null; sleep 0.6; rm -f /tmp/dhcpd.pid
cp conf/dhcpd.conf /etc/dhcp/dhcpd.conf
( ip netns exec $PC1 dhcpd -4 -f -d -cf /etc/dhcp/dhcpd.conf -lf /var/lib/dhcp/dhcpd.leases -pf /tmp/dhcpd.pid enp3s0 > /tmp/dhcpd4.log 2>&1 & ); sleep 1.5
cap(){ ip netns exec $1 tcpdump -i $2 -n -U -w pcap/$3.pcap >/dev/null 2>&1 & echo $! >> /tmp/l4caps; }
capstop(){ sleep 1; kill $(cat /tmp/l4caps) 2>/dev/null; wait 2>/dev/null; : > /tmp/l4caps; }
: > /tmp/l4caps
ts(){ tshark -r pcap/$1.pcap -t r "${@:2}" 2>/dev/null; }

rm -f /var/lib/dhcp/dhclient.leases
{ echo "#title: Підготовка: PC2 отримує адресу від DHCP-сервера PC1 (лаб. №3)"
  echo '[PC2]$ sudo dhclient -v enp3s0'; ip netns exec $PC2 dhclient -v enp3s0 2>&1 | grep -E 'DHCP|bound' 
  X $PC2 ifconfig enp3s0 | head -3
  X $PC2 route -n
} | tee shots/00_prep.txt > /dev/null

# ---------- Крок 1: перегляд правил ----------
{ echo "#title: Крок 1. Перегляд поточних правил (PC1)"
  echo '$ sudo iptables -L'; ip netns exec $PC1 iptables -L
  echo '$ sudo iptables -t nat -L'; ip netns exec $PC1 iptables -t nat -L
} | tee shots/01_list.txt >/dev/null
# ---------- Крок 2: очищення ----------
{ echo "#title: Крок 2. Очищення таблиць filter і nat"
  echo '$ sudo iptables -F'; ip netns exec $PC1 iptables -F
  echo '$ sudo iptables --table nat -F'; ip netns exec $PC1 iptables --table nat -F
  echo '$ sudo iptables -t nat -L'; ip netns exec $PC1 iptables -t nat -L
} | tee shots/02_flush.txt >/dev/null
# ---------- Крок 3: ip_forward ----------
sed -i "/all.forwarding=1/d" /etc/sysctl.conf; echo "net.ipv4.conf.all.forwarding=1" >> /etc/sysctl.conf
{ echo "#title: Крок 3. Увімкнення маршрутизації в ядрі Linux"
  echo '$ cat /proc/sys/net/ipv4/ip_forward   (до)'; ip netns exec $PC1 cat /proc/sys/net/ipv4/ip_forward
  echo '$ sudo sysctl -w net.ipv4.ip_forward=1'; ip netns exec $PC1 sysctl -w net.ipv4.ip_forward=1
  echo '$ cat /proc/sys/net/ipv4/ip_forward   (після)'; ip netns exec $PC1 cat /proc/sys/net/ipv4/ip_forward
  echo '$ echo "net.ipv4.conf.all.forwarding=1" >> /etc/sysctl.conf'; echo '$ tail -2 /etc/sysctl.conf'; tail -2 /etc/sysctl.conf
} | tee shots/03_forward.txt >/dev/null
# ---------- Крок 4: правило NAT ----------
{ echo "#title: Крок 4. Правило NAT (MASQUERADE) на PC1"
  echo '$ sudo iptables -t nat -A POSTROUTING -o wlp2s0 -s 10.0.0.0/24 -j MASQUERADE'
  ip netns exec $PC1 iptables -t nat -A POSTROUTING -o wlp2s0 -s 10.0.0.0/24 -j MASQUERADE; echo "(код повернення: $?)"
} | tee shots/04_rule.txt >/dev/null
# ---------- Крок 5: збереження ----------
install -d /etc/network
sed -i "/iptables-restore/d" /etc/network/interfaces 2>/dev/null; echo "post-up iptables-restore < /etc/iptables.rules" >> /etc/network/interfaces
{ echo "#title: Крок 5. Збереження правил (iptables-save) і автозавантаження"
  echo '$ sudo iptables-save > /etc/iptables.rules'; ip netns exec $PC1 iptables-save > /etc/iptables.rules
  echo '$ cat /etc/iptables.rules'; grep -v '^#' /etc/iptables.rules
  echo '$ tail -1 /etc/network/interfaces'; tail -1 /etc/network/interfaces
  echo '--- перевірка відновлення: очищаємо nat та завантажуємо правила з файлу ---'
  echo '$ sudo iptables -t nat -F ; sudo iptables-restore < /etc/iptables.rules'
  ip netns exec $PC1 iptables -t nat -F; ip netns exec $PC1 iptables-restore < /etc/iptables.rules
  echo '$ sudo iptables -t nat -S'; ip netns exec $PC1 iptables -t nat -S
} | tee shots/05_save.txt >/dev/null
# ---------- Крок 6 ----------
{ echo "#title: Крок 6. Перевірка доданого правила"
  echo '$ sudo iptables --table nat --list'; ip netns exec $PC1 iptables --table nat --list
} | tee shots/06_check.txt >/dev/null
# ---------- Крок 7: ping google.com з PC2 при захопленні ----------
cap $PC1 enp3s0 nat_inside; cap $PC1 wlp2s0 nat_outside; sleep 1
{ echo "#title: Крок 7. PC2: ping google.com (NAT працює)"
  echo '[PC2]$ cat /etc/resolv.conf'; ip netns exec $PC2 cat /etc/resolv.conf
  echo '[PC2]$ ping -c 3 google.com'; ip netns exec $PC2 ping -c 3 google.com
} | tee shots/07_ping.txt >/dev/null
capstop
{ echo "#title: Wireshark/tshark: інтерфейс enp3s0 (внутрішня мережа) - адреса джерела 10.0.0.10"
  echo '$ tshark -r nat_inside.pcap -Y "(dns && dns.qry.type != 12) || icmp" -t r'; ts nat_inside -Y '(dns && dns.qry.type != 12) || icmp'
} | tee shots/08_inside.txt >/dev/null
{ echo "#title: Wireshark/tshark: інтерфейс wlp2s0 (до роутера) - адреса джерела 192.168.1.2 (після NAT)"
  echo '$ tshark -r nat_outside.pcap -Y "(dns && dns.qry.type != 12) || icmp" -t r'; ts nat_outside -Y '(dns && dns.qry.type != 12) || icmp'
} | tee shots/09_outside.txt >/dev/null
{ echo "#title: Лічильники правила та таблиця трансляцій conntrack"
  echo '$ sudo iptables -t nat -L POSTROUTING -n -v'; ip netns exec $PC1 iptables -t nat -L POSTROUTING -n -v
  echo '$ sudo conntrack -L -p icmp'; ip netns exec $PC1 conntrack -L -p icmp 2>&1 | grep -v 'flow entries'
} | tee shots/10_conntrack.txt >/dev/null

# ================= TROUBLESHOOTING NAT =================
ip netns exec $PC1 ip neigh flush all; ip netns exec $PC2 ip neigh flush all
cap $PC1 enp3s0 ts1; sleep 1
{ echo "#title: Troubleshooting 1. Локальний зв'язок PC1 <-> PC2 та ARP"
  echo '[PC1]$ ping -c 2 10.0.0.10'; ip netns exec $PC1 ping -c 2 10.0.0.10 | grep -E 'bytes from|transmitted'
  echo '[PC2]$ ping -c 2 10.0.0.1'; ip netns exec $PC2 ping -c 2 10.0.0.1 | grep -E 'bytes from|transmitted'
  echo '[PC1]$ arp -n'; ip netns exec $PC1 arp -n
  echo '[PC2]$ arp -n'; ip netns exec $PC2 arp -n
} | tee shots/11_ts1.txt >/dev/null
capstop
{ echo "#title: Troubleshooting 1. Wireshark: ARP-запит і ARP-відповідь між PC1 і PC2"
  echo '$ tshark -r ts1.pcap -Y "arp || icmp" -t r'; ts ts1 -Y 'arp || icmp'
} | tee shots/11b_ts1_arp.txt >/dev/null
{ echo "#title: Troubleshooting 2-3. Доступ PC1 до Інтернету; таблиці маршрутизації"
  echo '[PC1]$ ping -c 2 google.com'; ip netns exec $PC1 ping -c 2 google.com | grep -E 'bytes from|transmitted'
  echo '[PC1]$ route -n   (gateway - роутер 192.168.1.1)'; ip netns exec $PC1 route -n
  echo '[PC2]$ route -n   (gateway - PC1 10.0.0.1)'; ip netns exec $PC2 route -n
} | tee shots/12_ts2.txt >/dev/null
{ echo "#title: Troubleshooting 4-5. Конфігурація і стан DHCP-сервера"
  echo '[PC1]$ cat /etc/dhcp/dhcpd.conf'; cat /etc/dhcp/dhcpd.conf
  echo '[PC1]$ pgrep -a dhcpd   (відповідник systemctl status isc-dhcp-server)'; pgrep -a dhcpd | cut -c1-90
} | tee shots/13_ts3.txt >/dev/null
{ echo "#title: Troubleshooting 6-7. Правила NAT та зв'язок PC2 з DNS"
  echo '[PC1]$ sudo iptables -t nat -L -n -v'; ip netns exec $PC1 iptables -t nat -L POSTROUTING -n -v
  echo '[PC2]$ ping -c 2 192.168.1.1   (DNS роутера)'; ip netns exec $PC2 ping -c 2 192.168.1.1 | grep -E 'bytes from|transmitted'
  echo '[PC2]$ ping -c 2 8.8.8.8   (DNS Google)'; ip netns exec $PC2 ping -c 2 8.8.8.8 | grep -E 'bytes from|transmitted'
} | tee shots/14_ts4.txt >/dev/null

# --- Несправність 1: відсутнє правило NAT
ip netns exec $PC1 iptables -t nat -F
cap $PC1 enp3s0 fault1_in; cap $PC1 wlp2s0 fault1_out; sleep 1
{ echo "#title: Несправність 1: правило NAT відсутнє - Інтернету на PC2 немає"
  echo '[PC1]$ sudo iptables -t nat -L POSTROUTING -n'; ip netns exec $PC1 iptables -t nat -L POSTROUTING -n
  echo '[PC2]$ ping -c 3 -W 1 8.8.8.8'; ip netns exec $PC2 ping -c 3 -W 1 8.8.8.8
} | tee shots/15_fault1.txt >/dev/null
capstop
{ echo "#title: Несправність 1: Wireshark - пакети йдуть назовні з приватною адресою 10.0.0.10, відповіді немає"
  echo '$ tshark -r fault1_out.pcap -Y icmp -t r   (інтерфейс wlp2s0)'; ts fault1_out -Y icmp
  echo '=> адреса джерела не замінена (10.0.0.10), роутер не знає зворотного маршруту до 10.0.0.0/8'
  echo '--- усунення: додаємо правило MASQUERADE ---'
  echo '[PC1]$ sudo iptables -t nat -A POSTROUTING -o wlp2s0 -s 10.0.0.0/24 -j MASQUERADE'
  ip netns exec $PC1 iptables -t nat -A POSTROUTING -o wlp2s0 -s 10.0.0.0/24 -j MASQUERADE
  echo '[PC2]$ ping -c 2 8.8.8.8'; ip netns exec $PC2 ping -c 2 8.8.8.8 | grep -E 'bytes from|transmitted'
} | tee shots/16_fault1_fix.txt >/dev/null

# --- Несправність 2: вимкнено ip_forward
ip netns exec $PC1 sysctl -qw net.ipv4.ip_forward=0
cap $PC1 enp3s0 fault2_in; cap $PC1 wlp2s0 fault2_out; sleep 1
{ echo "#title: Несправність 2: маршрутизацію в ядрі вимкнено (ip_forward=0)"
  echo '[PC1]$ cat /proc/sys/net/ipv4/ip_forward'; ip netns exec $PC1 cat /proc/sys/net/ipv4/ip_forward
  echo '[PC1]$ sudo iptables -t nat -L POSTROUTING -n   (правило є!)'; ip netns exec $PC1 iptables -t nat -L POSTROUTING -n
  echo '[PC2]$ ping -c 3 -W 1 8.8.8.8'; ip netns exec $PC2 ping -c 3 -W 1 8.8.8.8
} | tee shots/17_fault2.txt >/dev/null
capstop
{ echo "#title: Несправність 2: Wireshark - запити приходять на enp3s0, але назовні (wlp2s0) не виходять"
  echo '$ tshark -r fault2_in.pcap -Y icmp -t r   (enp3s0, внутрішня мережа)'; ts fault2_in -Y icmp
  echo '$ tshark -r fault2_out.pcap -Y icmp -t r   (wlp2s0, назовні)'; ts fault2_out -Y icmp; echo "(пакетів ICMP: $(ts fault2_out -Y icmp | wc -l))"
  echo '--- усунення ---'
  echo '[PC1]$ sudo sysctl -w net.ipv4.ip_forward=1'; ip netns exec $PC1 sysctl -w net.ipv4.ip_forward=1
  echo '[PC2]$ ping -c 2 8.8.8.8'; ip netns exec $PC2 ping -c 2 8.8.8.8 | grep -E 'bytes from|transmitted'
} | tee shots/18_fault2_fix.txt >/dev/null

# --- Крок 8: статична адреса на клієнті -> dhclient вручну
ip netns exec $PC2 dhclient -r enp3s0 2>/dev/null; ip netns exec $PC2 ip addr flush dev enp3s0
{ echo "#title: Troubleshooting 8. Клієнт без адреси - отримуємо її вручну"
  echo '[PC2]$ ifconfig enp3s0'; ip netns exec $PC2 ifconfig enp3s0 | head -2
  echo '[PC2]$ sudo dhclient enp3s0'; ip netns exec $PC2 dhclient enp3s0
  echo '[PC2]$ ifconfig enp3s0'; ip netns exec $PC2 ifconfig enp3s0 | head -2
  echo '[PC2]$ ping -c 2 google.com'; ip netns exec $PC2 ping -c 2 google.com | grep -E 'bytes from|transmitted'
} | tee shots/19_ts8.txt >/dev/null
echo DONE
