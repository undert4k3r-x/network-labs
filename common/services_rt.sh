#!/bin/bash
# Запуск сервісів "роутера/Інтернету" в просторі імен ${1}rt: DNS (dnsmasq) та HTTP-сервери
p=${1:-lab}; RT=${p}rt; D=$(dirname $(readlink -f $0)); W=/tmp/${p}_www
mkdir -p $W/router $W/site
cat > $W/router/index.html <<H
<!DOCTYPE html><html lang="uk"><head><meta charset="utf-8"><title>Router admin</title></head>
<body><h1>Home Router 192.168.1.1</h1><p>Status: online. Connected clients: 1</p></body></html>
H
cat > $W/site/index.html <<H
<!DOCTYPE html><html lang="uk"><head><meta charset="utf-8"><title>Example Domain</title></head>
<body><h1>Example Domain</h1><p>This domain is for use in illustrative examples in documents.</p></body></html>
H
pkill -f "dnsmasq.*${p}rt" 2>/dev/null || true
ip netns exec $RT dnsmasq --no-daemon --no-resolv --no-hosts --listen-address=192.168.1.1 --listen-address=8.8.8.8 \
  --bind-interfaces --address=/example.com/93.184.216.34 --address=/google.com/93.184.216.34 --address=/router.lan/192.168.1.1 \
  --pid-file=/tmp/${p}rt_dnsmasq.pid --log-facility=/tmp/${p}_dnsmasq.log > /dev/null 2>&1 &
( cd $W/router; ip netns exec $RT python3 -m http.server 80 --bind 192.168.1.1 >/tmp/${p}_http_router.log 2>&1 & )
( cd $W/site;   ip netns exec $RT python3 -m http.server 80 --bind 93.184.216.34 >/tmp/${p}_http_site.log 2>&1 & )
sleep 1
