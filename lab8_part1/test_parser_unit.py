"""Модульні тести парсера (не потребують мережі): pytest test_parser_unit.py"""
import parser as p

SAMPLE = """Connecting to host 10.0.0.1, port 5201
[ ID] Interval           Transfer     Bitrate         Retr  Cwnd
[  5]   0.00-1.00   sec  3.91 MBytes  32.8 Mbits/sec    0    320 KBytes
[  5]   1.00-2.00   sec  1.20 GBytes  10.3 Gbits/sec   12   3.00 MBytes
- - - - - - - - - - - - - - - - - - - - - - - - -
[ ID] Interval           Transfer     Bitrate         Retr
[  5]   0.00-2.00   sec  1.20 GBytes  5.17 Gbits/sec   12             sender
"""

def test_parser_returns_only_interval_lines():
    r = p.parser(SAMPLE)
    assert len(r) == 2
    assert tuple(r[0]) == p.KEYS

def test_units_are_normalized():
    r = p.parser(SAMPLE)
    assert r[0] == {'Interval': '0.00-1.00', 'Transfer': 3.91, 'Bitrate': 32.8, 'Retr': 0.0, 'Cwnd': 320.0}
    assert r[1]['Transfer'] == 1200.0 and r[1]['Bitrate'] == 10300.0 and r[1]['Cwnd'] == 3000.0

def test_empty_output():
    assert p.parser('') == []
