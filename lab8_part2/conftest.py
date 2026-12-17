"""Фікстури pytest: server (SSH + iperf3-сервер) та client (iperf3-клієнт через subprocess).

Налаштування вказуються змінними оточення (значення за замовчуванням - для лабораторного стенду):
  IPERF_SERVER_IP, IPERF_SSH_USER, IPERF_SSH_PASSWORD,
  IPERF_SERVER_CMD   - команда запуску iperf-сервера на віддаленому вузлі,
  IPERF_CLIENT_ARGS  - додаткові параметри iperf3-клієнта (наприклад, "-b 10M").
"""
import os
import shlex
import socket
import subprocess
import time

import paramiko
import pytest

# Дані сервера, які використовуються для підключення по ssh та підняття iperf-сервера
server_ip = os.environ.get('IPERF_SERVER_IP', '10.0.0.1')
username = os.environ.get('IPERF_SSH_USER', 'labtester')
password = os.environ.get('IPERF_SSH_PASSWORD', 'labpass123')
server_cmd = os.environ.get('IPERF_SERVER_CMD', 'iperf3 -s -D')
client_args = shlex.split(os.environ.get('IPERF_CLIENT_ARGS', ''))
IPERF_PORT = 5201


def _port_open(host, port, timeout=0.3):
    with socket.socket() as s:
        s.settimeout(timeout)
        return s.connect_ex((host, port)) == 0


@pytest.fixture(scope='function')
def server():
    """Підключається до сервера по SSH (paramiko) і піднімає iperf3-сервер.
    Після тесту зупиняє iperf3 та закриває SSH-з'єднання (teardown після yield).

    :return: повідомлення про помилку від сервера (порожній рядок, якщо помилок немає)
    """
    ssh = paramiko.SSHClient()
    ssh.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    ssh.connect(server_ip, username=username, password=password, timeout=10,
                allow_agent=False, look_for_keys=False)
    _, stdout, stderr = ssh.exec_command(server_cmd)
    stdout.channel.recv_exit_status()
    error = stderr.read().decode().strip()
    for _ in range(20):                      # чекаємо, поки сервер почне слухати порт
        if _port_open(server_ip, IPERF_PORT):
            break
        time.sleep(0.25)
    yield error
    ssh.exec_command('pkill iperf3')         # teardown: зупиняємо сервер і закриваємо SSH
    time.sleep(0.3)
    ssh.close()


@pytest.fixture(scope='function')
def client(server):
    """Підключається до iperf3-сервера (subprocess) та повертає вивід і помилку клієнта.

    :param server: фікстура сервера (гарантує, що iperf-сервер піднято)
    :return: (stdout, stderr) iperf3-клієнта
    """
    cmd = ['iperf3', '-c', server_ip, '-i', '1', '-t', '10', *client_args]
    process = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    stdout, stderr = process.communicate()
    if process.returncode != 0 and not stderr:
        stderr = stdout.strip() or f'iperf3 завершився з кодом {process.returncode}'
    return stdout, stderr
