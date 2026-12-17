"""Парсер виводу iperf3-клієнта (модуль re).

Рядок інтервалу iperf3 має вигляд:
[  5]   1.00-2.00   sec  3.91 MBytes  32.8 Mbits/sec    0    320 KBytes
Підсумкові рядки (sender / receiver) і службові рядки до результату не потрапляють:
регулярний вираз вимагає наявності всіх п'яти полів, зокрема Cwnd.
"""
import re

# [ ID] Interval Transfer Bitrate Retr Cwnd
REGEXP = (r'\[\s*(?P<id>\d+)\]\s+'
          r'(?P<interval>[0-9.]+-[0-9.]+)\s+sec\s+'
          r'(?P<transfer>[0-9.]+)\s+(?P<transfer_unit>[KMGT]?)Bytes\s+'
          r'(?P<bitrate>[0-9.]+)\s+(?P<bitrate_unit>[KMGT]?)bits/sec\s+'
          r'(?P<retr>\d+)\s+'
          r'(?P<cwnd>[0-9.]+)\s+(?P<cwnd_unit>[KMGT]?)Bytes')
KEYS = ('Interval', 'Transfer', 'Bitrate', 'Retr', 'Cwnd')

_PATTERN = re.compile(REGEXP)
# множники для приведення до МБайт / Мбіт/с / КБайт
_TO_MEGA = {'': 1e-6, 'K': 1e-3, 'M': 1.0, 'G': 1e3, 'T': 1e6}
_TO_KILO = {'': 1e-3, 'K': 1.0, 'M': 1e3, 'G': 1e6, 'T': 1e9}


def parser(output):
    """Розбирає вивід iperf3-клієнта.

    :param output: рядок зі стандартним виводом iperf3
    :return: список словників {'Interval': '1.00-2.00', 'Transfer': 3.91 (МБайт),
             'Bitrate': 32.8 (Мбіт/с), 'Retr': 0.0, 'Cwnd': 320.0 (КБайт)}
    """
    result = []
    for line in output.splitlines():
        m = _PATTERN.search(line)
        if not m:
            continue
        result.append(dict(zip(KEYS, (
            m.group('interval'),
            round(float(m.group('transfer')) * _TO_MEGA[m.group('transfer_unit')], 3),
            round(float(m.group('bitrate')) * _TO_MEGA[m.group('bitrate_unit')], 3),
            float(m.group('retr')),
            round(float(m.group('cwnd')) * _TO_KILO[m.group('cwnd_unit')], 3)))))
    return result
