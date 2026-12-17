"""Лабораторна №8, частина 1. Підключення клієнта до iperf3-сервера через subprocess,
парсинг результату та перевірка пропускної здатності.

Сервер піднімається вручну в окремому терміналі:  iperf3 -s
Запуск:  python3 iperf_client.py <IP сервера> [-t секунд] [-b біт/с] [--min-transfer МБайт] [--min-bitrate Мбіт/с]
Код завершення: 0 - тест пройдено, 1 - тест не пройдено, 2 - помилка підключення.
"""
# Імпортуємо необхідний модуль, для виконання Linux команд із скрипта
import argparse
import subprocess
import sys

import parser as iperf_parser   # власний парсер виводу iperf3 (parser.py)

# Ip-адреса вашого iperf3 сервера (може бути передана аргументом командного рядка).
server_ip = '10.0.0.1'


def client(server_ip, duration=10, extra_args=()):
    """Підключається до iperf3-сервера та повертає вивід і помилку.

    :param server_ip: адреса сервера, до якого підключається клієнт
    :param duration: тривалість тесту, с
    :param extra_args: додаткові параметри iperf3 (наприклад, ('-b', '10M'))
    :return: (stdout, stderr) - вивід клієнта та повідомлення про помилку
    """
    cmd = ['iperf3', '-c', server_ip, '-i', '1', '-t', str(duration), *extra_args]
    process = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    stdout, stderr = process.communicate()
    if process.returncode != 0 and not stderr:
        # iperf3 виводить частину помилок у stdout - повертаємо їх як помилку
        stderr = stdout.strip() or f'iperf3 завершився з кодом {process.returncode}'
    return stdout, stderr


def main():
    ap = argparse.ArgumentParser(description='iperf3-клієнт з перевіркою Transfer і Bitrate')
    ap.add_argument('ip', nargs='?', default=server_ip)
    ap.add_argument('-t', '--time', type=int, default=10)
    ap.add_argument('-b', '--bitrate', default=None, help='обмеження швидкості клієнта, напр. 10M')
    ap.add_argument('--min-transfer', type=float, default=2.0, help='мінімум Transfer, МБайт')
    ap.add_argument('--min-bitrate', type=float, default=20.0, help='мінімум Bitrate, Мбіт/с')
    a = ap.parse_args()

    extra = ('-b', a.bitrate) if a.bitrate else ()
    result, error = client(a.ip, a.time, extra)
    if error:                                   # є помилка - виводимо її та завершуємо скрипт
        print('ПОМИЛКА:', error)
        print('TEST ERROR: не вдалося підключитися до iperf-сервера')
        sys.exit(2)

    result_list = iperf_parser.parser(result)
    ok = bool(result_list)
    print(f'Критерій: Transfer > {a.min_transfer} МБайт та Bitrate > {a.min_bitrate} Мбіт/с')
    for value in result_list:                   # виводимо лише інтервали, що задовольняють умову
        good = value['Transfer'] > a.min_transfer and value['Bitrate'] > a.min_bitrate
        ok = ok and good
        if good:
            print(value)
        else:
            print('НЕ ПРОЙШОВ:', value)
    print(f'Інтервалів розпізнано: {len(result_list)}')
    print('TEST PASSED' if ok else 'TEST FAILED')
    sys.exit(0 if ok else 1)


if __name__ == '__main__':
    main()
