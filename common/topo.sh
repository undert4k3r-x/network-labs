#!/bin/bash
# Спільна топологія стенду для лабораторних 3-6, 8.
#   [rt: "роутер/Інтернет"] --(wlp2s0/eth0)-- [PC1: сервер/шлюз] --(enp3s0)-- [PC2: клієнт]
# rt:  192.168.1.1/24 (роутер, DNS, веб), 8.8.8.8 (DNS Google), 93.184.216.34 (example.com)
# PC1: wlp2s0 192.168.1.2/24 (вихід в Інтернет), enp3s0 10.0.0.1/8 (локальна мережа)
# PC2: enp3s0 (адресу отримує по DHCP)
# Використання: topo.sh up|down <префікс>
set -e
act=$1; p=${2:-lab}
PC1=${p}pc1; PC2=${p}pc2; RT=${p}rt
down(){ for n in $PC1 $PC2 $RT; do
   pids=$(ip netns pids $n 2>/dev/null || true); [ -n "$pids" ] && kill $pids 2>/dev/null || true
   ip netns del $n 2>/dev/null || true; done; rm -rf /etc/netns/$PC2 /etc/netns/$PC1 /etc/netns/$RT; }
up(){
  down; sleep 0.3
  for n in $PC1 $PC2 $RT; do ip netns add $n; ip netns exec $n ip link set lo up; done
  ip link add ${p}a type veth peer name ${p}b; ip link add ${p}c type veth peer name ${p}d
  ip link set ${p}a netns $PC1 name enp3s0; ip link set ${p}b netns $PC2 name enp3s0
  ip link set ${p}c netns $PC1 name wlp2s0; ip link set ${p}d netns $RT name eth0
  ip netns exec $PC1 ip addr add 10.0.0.1/8 brd + dev enp3s0
  ip netns exec $PC1 ip addr add 192.168.1.2/24 dev wlp2s0
  ip netns exec $RT ip addr add 192.168.1.1/24 dev eth0
  ip netns exec $RT ip addr add 8.8.8.8/32 dev lo
  ip netns exec $RT ip addr add 93.184.216.34/32 dev lo
  for n in $PC1:enp3s0 $PC1:wlp2s0 $PC2:enp3s0 $RT:eth0; do ip netns exec ${n%%:*} ip link set ${n##*:} up; done
  ip netns exec $PC1 ip route add default via 192.168.1.1
  # окремі resolv.conf для кожного вузла (ip netns підмонтовує їх замість /etc/resolv.conf)
  for n in $PC1 $PC2 $RT; do mkdir -p /etc/netns/$n; : > /etc/netns/$n/resolv.conf; done
  echo "nameserver 192.168.1.1" > /etc/netns/$PC1/resolv.conf
}
case $act in up) up;; down) down;; esac
