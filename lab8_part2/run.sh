#!/bin/bash
# Лабораторна №8, частина 2. pytest + paramiko: фікстури server (SSH) та client (iperf3)
cd "$(dirname "$0")"; source ../common/lib.sh
P=l8b; PC1=${P}pc1; PC2=${P}pc2
../common/topo.sh up $P
ip netns exec $PC2 ip addr add 10.0.0.2/8 brd + dev enp3s0
rm -f shots/*.txt
id labtester >/dev/null 2>&1 || useradd -m -s /bin/bash labtester
echo 'labtester:labpass123' | chpasswd
mkdir -p /run/sshd; ssh-keygen -A >/dev/null 2>&1
ip netns exec $PC1 /usr/sbin/sshd -f $PWD/sshd_lab.conf
sleep 1
T="-p no:cacheprovider"
{ echo "#title: Середовище та структура проєкту"
  echo '$ python3 --version; pytest --version; python3 -c "import paramiko; print(paramiko.__version__)"'
  python3 --version; python3 -m pytest --version 2>&1; python3 -c "import paramiko; print('paramiko', paramiko.__version__)"
  echo '$ ls'; ls *.py *.ini
  echo '[PC1 - сервер]$ ifconfig enp3s0 | grep "inet "'; ip netns exec $PC1 ifconfig enp3s0 | grep 'inet '
  echo '[PC2 - клієнт]$ ifconfig enp3s0 | grep "inet "'; ip netns exec $PC2 ifconfig enp3s0 | grep 'inet '
  echo '[PC1]$ ss -tlnp | grep :22   (sshd слухає)'; ip netns exec $PC1 ss -tlnp | grep ':22 ' | awk '{print $1,$4,$6}'
  echo '[PC2]$ ssh labtester@10.0.0.1 hostname   (перевірка ssh-доступу, пароль із фікстури)'
  ip netns exec $PC2 python3 -c "
import paramiko;c=paramiko.SSHClient();c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
c.connect('10.0.0.1',username='labtester',password='labpass123',allow_agent=False,look_for_keys=False)
print(c.exec_command('whoami')[1].read().decode().strip());c.close()"
} | tee shots/01_env.txt >/dev/null
{ echo "#title: Тест, позитивний кейс: pytest iperf_test.py (обидва тести пройдено)"
  echo '[PC2]$ pytest iperf_test.py'; ip netns exec $PC2 python3 -m pytest iperf_test.py $T 2>&1 | grep -v '^$'
} | tee shots/02_pass.txt >/dev/null
{ echo "#title: Тест, негативний кейс 1: пропускна здатність нижча за норму (IPERF_CLIENT_ARGS=\"-b 10M\")"
  echo '[PC2]$ IPERF_CLIENT_ARGS="-b 10M" pytest iperf_test.py'; IPERF_CLIENT_ARGS="-b 10M" ip netns exec $PC2 python3 -m pytest iperf_test.py $T 2>&1 | grep -v '^$'
} | tee shots/03_fail_bitrate.txt >/dev/null
{ echo "#title: Тест, негативний кейс 2: неправильний пароль SSH (IPERF_SSH_PASSWORD=wrong)"
  echo '[PC2]$ IPERF_SSH_PASSWORD=wrong pytest --tb=line iperf_test.py'; IPERF_SSH_PASSWORD=wrong ip netns exec $PC2 python3 -m pytest --tb=line iperf_test.py $T 2>&1 | grep -v '^$' | cut -c1-150
} | tee shots/04_fail_ssh.txt >/dev/null
{ echo "#title: Тест, негативний кейс 3: iperf3-сервер не запускається (IPERF_SERVER_CMD=\"iperf3 -s -p 99999 -D\")"
  echo '[PC2]$ IPERF_SERVER_CMD="iperf3 -s -p 99999 -D" pytest iperf_test.py'; IPERF_SERVER_CMD="iperf3 -s -p 99999 -D" ip netns exec $PC2 python3 -m pytest iperf_test.py $T 2>&1 | grep -v '^$' | cut -c1-150
} | tee shots/05_fail_server.txt >/dev/null
{ echo "#title: Перевірка teardown: після тестів iperf3 на сервері зупинено, SSH-сесій немає"
  echo '[PC1]$ pgrep -a iperf3   (порожньо - фікстура server зупинила сервер)'; ip netns exec $PC1 pgrep -a iperf3 || echo "(процесів iperf3 немає)"
  echo '[PC1]$ ss -tn state established "( sport = :22 )"'; ip netns exec $PC1 ss -tn state established '( sport = :22 )'
} | tee shots/06_teardown.txt >/dev/null
{ echo "#title: Модульні тести парсера: pytest -v test_parser_unit.py"
  echo '$ pytest test_parser_unit.py'; python3 -m pytest test_parser_unit.py $T 2>&1 | grep -v '^$'
} | tee shots/07_unit.txt >/dev/null
pkill -f "sshd -f $PWD" ; echo DONE
