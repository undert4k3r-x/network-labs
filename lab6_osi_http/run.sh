#!/bin/bash
# Лабораторна №6. Модель OSI. Інкапсуляція: розподіл стеку протоколів для одного HTTP-сеансу
cd "$(dirname "$0")"; source ../common/lib.sh
P=l6; PC1=${P}pc1; PC2=${P}pc2; RT=${P}rt
../common/topo.sh up $P; ../common/services_rt.sh $P
rm -f pcap/*.pcap shots/*.txt facts.json; install -d /var/lib/dhcp; : > /var/lib/dhcp/dhcpd.leases; rm -f /var/lib/dhcp/dhclient.leases
pkill dhcpd 2>/dev/null; sleep 0.6; rm -f /tmp/dhcpd.pid; cp conf/dhcpd.conf /etc/dhcp/dhcpd.conf
ts(){ tshark -r pcap/$1.pcap -t r "${@:2}" 2>/dev/null; }
F(){ tshark -r pcap/session.pcap "$@" 2>/dev/null; }

# Кроки 2-3: DHCP-сервер і NAT на PC1
( ip netns exec $PC1 dhcpd -4 -f -d -cf /etc/dhcp/dhcpd.conf -lf /var/lib/dhcp/dhcpd.leases -pf /tmp/dhcpd.pid enp3s0 > /tmp/dhcpd6.log 2>&1 & ); sleep 1.5
ip netns exec $PC1 sysctl -qw net.ipv4.ip_forward=1
ip netns exec $PC1 iptables -t nat -F; ip netns exec $PC1 iptables -t nat -A POSTROUTING -o wlp2s0 -s 10.0.0.0/24 -j MASQUERADE
{ echo "#title: Кроки 1-3. PC1: DHCP-сервер запущено, NAT налаштовано"
  echo '[PC1]$ sudo dhcpd   (сервер слухає enp3s0)'; pgrep -a dhcpd | cut -c1-80
  echo '[PC1]$ sudo sysctl -w net.ipv4.ip_forward=1'; ip netns exec $PC1 sysctl net.ipv4.ip_forward
  echo '[PC1]$ sudo iptables -t nat -L POSTROUTING -n'; ip netns exec $PC1 iptables -t nat -L POSTROUTING -n
  echo '[PC2]$ ifconfig enp3s0 | head -2   (до отримання адреси)'; ip netns exec $PC2 ifconfig enp3s0 | head -2
} | tee shots/01_prep.txt >/dev/null

# Крок 4: Wireshark на PC1 (захоплення всього сеансу)
ip netns exec $PC1 tcpdump -i enp3s0 -n -U -w pcap/session.pcap >/dev/null 2>&1 & TP=$!
ip netns exec $PC1 tcpdump -i wlp2s0 -n -U -w pcap/session_outside.pcap >/dev/null 2>&1 & TP2=$!
sleep 1
# Крок 5: PC2 отримує адресу
{ echo "#title: Крок 5. PC2: sudo dhclient -v enp3s0"
  echo '[PC2]$ sudo dhclient -v enp3s0'; ip netns exec $PC2 dhclient -v enp3s0 2>&1 | grep -E 'DHCP|bound'
} | tee shots/02_dhclient.txt >/dev/null
sleep 1
# Кроки 7-9
{ echo "#title: Кроки 7-9. Шлюз за замовчуванням, IP-адреса PC2, ping з PC1"
  echo '[PC2]$ route -n   (default gateway = адреса PC1)'; ip netns exec $PC2 route -n
  echo '[PC2]$ ifconfig enp3s0 | grep inet'; ip netns exec $PC2 ifconfig enp3s0 | grep 'inet '
  echo '[PC1]$ ping -c 2 10.0.0.10'; ip netns exec $PC1 ping -c 2 10.0.0.10 | grep -E 'bytes from|transmitted'
} | tee shots/03_check.txt >/dev/null
# HTTP-сеанс: браузер на PC2 відкриває сторінку. Спочатку IP роутера, потім доменне ім'я
ip netns exec $PC2 ip neigh flush all; sleep 0.5
{ echo "#title: HTTP-сеанс 1. PC2: відкриваємо сторінку роутера за IP-адресою (curl -v http://192.168.1.1/)"
  echo '[PC2]$ curl -v http://192.168.1.1/'; ip netns exec $PC2 curl --noproxy '*' -sv http://192.168.1.1/ 2>&1 | grep -v 'Uses proxy'
} | tee shots/04_http_router.txt >/dev/null
sleep 1
ip netns exec $PC2 ip neigh flush all
# проміжна мітка у захопленні: ping не потрібен, просто фіксуємо кількість кадрів до другого сеансу
N1=$(tshark -r pcap/session.pcap 2>/dev/null | wc -l)
{ echo "#title: HTTP-сеанс 2. PC2: сторінка за доменним іменем (DNS + ARP + TCP + HTTP)"
  echo '[PC2]$ curl -v http://example.com/'; ip netns exec $PC2 curl --noproxy '*' -sv http://example.com/ 2>&1 | grep -v 'Uses proxy'
} | tee shots/05_http_domain.txt >/dev/null
sleep 1.5; kill $TP $TP2; wait $TP $TP2 2>/dev/null; sleep 0.5

# ---------- Аналіз ----------
{ echo "#title: Wireshark/tshark: усі пакети сеансу на PC1 (enp3s0), що передують HTTP-сеансам: DHCP та ARP"
  echo '$ tshark -r session.pcap -t r -Y "bootp || arp"'; ts session -Y 'bootp || arp'
} | tee shots/06_dhcp_arp.txt >/dev/null
{ echo "#title: Wireshark/tshark: HTTP-сеанс 2 (example.com): DNS, ARP, TCP, HTTP"
  echo '$ tshark -r session.pcap -t r -Y "frame.number > '$N1'"'; ts session -Y "frame.number > $N1"
} | tee shots/07_session2.txt >/dev/null
{ echo "#title: Ієрархія протоколів у захопленні (Statistics -> Protocol Hierarchy)"
  echo '$ tshark -r session.pcap -q -z io,phs'; tshark -r pcap/session.pcap -q -z io,phs 2>/dev/null | grep -v '^=' | cut -c1-90
} | tee shots/08_hierarchy.txt >/dev/null

GETN=$(F -Y 'http.request && http.host=="example.com"' -T fields -e frame.number | head -1)
{ echo "#title: Інкапсуляція: пакет HTTP GET (кадр $GETN) - усі рівні моделі OSI в одному кадрі"
  echo '$ tshark -r session.pcap -Y "frame.number=='$GETN'" -V   (скорочено)'
  F -Y "frame.number==$GETN" -V | grep -E "^(Frame|Ethernet II|Internet Protocol|Transmission Control|Hypertext)|^    (Interface id|Encapsulation type|Frame Length|Destination: |Source: |Type: |Source Address|Destination Address|Time to Live|Protocol: |Source Port|Destination Port|Sequence Number \(raw\)|Flags: |Window: )|^        (GET|Host|User-Agent|Accept)|Request (Method|URI|Version)|Host:|User-Agent:|Accept:" | cut -c1-112
} | tee shots/09_layers.txt >/dev/null

# факти для звіту
python3 - <<PY
import subprocess,json
def f(*a):
    return subprocess.run(['tshark','-r','pcap/session.pcap']+list(a),capture_output=True,text=True).stdout.strip().split('\n')
def first(flt,fields):
    out=f('-Y',flt,'-T','fields',*sum([['-e',x] for x in fields],[]))
    return out[0].split('\t') if out and out[0] else None
N1=$N1
d={}
d['dhcp_discover']=first('dhcp.option.dhcp==1',['frame.number','eth.src','eth.dst','ip.src','ip.dst'])
d['dhcp_offer']=first('dhcp.option.dhcp==2',['frame.number','ip.src','ip.dst','dhcp.ip.your'])
d['dhcp_request']=first('dhcp.option.dhcp==3',['frame.number'])
d['dhcp_ack']=first('dhcp.option.dhcp==5',['frame.number'])
d['arp_req']=first('arp.opcode==1 && frame.number>%d'%N1,['frame.number','eth.src','eth.dst','arp.dst.proto_ipv4'])
d['arp_rep']=first('arp.opcode==2 && frame.number>%d'%N1,['frame.number','eth.src','eth.dst','arp.src.hw_mac'])
d['dns_q']=first('dns.flags.response==0 && dns.qry.type==1 && frame.number>%d'%N1,['frame.number','ip.src','ip.dst','udp.srcport','udp.dstport','dns.qry.name'])
d['dns_r']=first('dns.flags.response==1 && dns.qry.type==1 && frame.number>%d'%N1,['frame.number','dns.a'])
d['syn']=first('tcp.flags.syn==1 && tcp.flags.ack==0 && tcp.dstport==80 && ip.dst==93.184.216.34',['frame.number','ip.src','ip.dst','tcp.srcport','tcp.dstport'])
d['synack']=first('tcp.flags.syn==1 && tcp.flags.ack==1 && ip.src==93.184.216.34',['frame.number'])
d['http_get']=first('http.request && http.host=="example.com"',['frame.number','eth.src','eth.dst','ip.src','ip.dst','ip.ttl','tcp.srcport','tcp.dstport','frame.len','http.request.method','http.request.uri'])
d['http_resp']=first('http.response && ip.src==93.184.216.34',['frame.number','http.response.code','http.content_type','http.content_length','http.server'])
d['fin']=first('tcp.flags.fin==1 && ip.src==93.184.216.34',['frame.number'])
d['total_frames_session2']=len(f('-Y','frame.number>%d'%N1))
json.dump(d,open('facts.json','w'),ensure_ascii=False,indent=1)
print(json.dumps(d,ensure_ascii=False,indent=1))
PY
echo DONE
