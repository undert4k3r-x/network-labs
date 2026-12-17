"""Демонстрація основних функцій модуля re на рядку виводу iperf3."""
import re

line = '[  5]   1.00-2.00   sec  3.91 MBytes  32.8 Mbits/sec    0    320 KBytes'
pat = r'\[\s*(\d+)\]\s+([0-9.]+-[0-9.]+)\s+sec'
print('match    :', re.match(pat, line).groups())
print('search   :', re.search(r'([0-9.]+)\s+Mbits/sec', line).group(1))
print('findall  :', re.findall(r'[0-9.]+(?=\s+[KM]?Bytes)', line))
print('finditer :', [m.span() for m in re.finditer(r'\d+\.\d+', line)])
rx = re.compile(r'(?P<value>[0-9.]+)\s+(?P<unit>[KMG]?bits/sec)')
print('compile  :', rx.search(line).groupdict())
print('fullmatch:', bool(re.fullmatch(r'[0-9.]+-[0-9.]+', '1.00-2.00')), bool(re.fullmatch(r'[0-9.]+-[0-9.]+', '1.00-2.00 sec')))
