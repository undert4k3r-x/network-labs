"""Модульні тести парсера (без мережі)."""
import parser as p

SAMPLE = """[ ID] Interval           Transfer     Bitrate         Retr  Cwnd
[  5]   0.00-1.00   sec  3.91 MBytes  32.8 Mbits/sec    0    320 KBytes
[  5]   1.00-2.00   sec  1.20 GBytes  10.3 Gbits/sec   12   3.00 MBytes
[ ID] Interval           Transfer     Bitrate         Retr
[  5]   0.00-2.00   sec  1.20 GBytes  5.17 Gbits/sec   12             sender
"""

def test_only_interval_lines_are_parsed():
    assert len(p.parser(SAMPLE)) == 2

def test_units_are_normalized():
    r = p.parser(SAMPLE)
    assert r[0]['Transfer'] == 3.91 and r[0]['Bitrate'] == 32.8 and r[0]['Cwnd'] == 320.0
    assert r[1]['Transfer'] == 1200.0 and r[1]['Bitrate'] == 10300.0
