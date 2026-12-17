# Лабораторні роботи: мережі, QA Embedded Testing, автоматизація тестування

Виконав: студент групи ІК-32 Майборода Михайло Ігорович
КПІ ім. Ігоря Сікорського, ФІОТ, кафедра інформаційних систем та технологій

| Каталог | Лабораторна робота | Звіт |
|---|---|---|
| `lab2_arp` | №2. Налаштування мережного оточення, тестування протоколу ARP (варіант 3) | `reports/Lab2_ARP_report.docx` |
| `lab3_dhcp` | №3. DHCP-сервер, DNS, тестування DHCP (варіант 3) | `reports/Lab3_DHCP_report.docx` |
| `lab4_nat` | №4. NAT за допомогою iptables, траблшутінг мережі | `reports/Lab4_NAT_report.docx` |
| `lab5_tcp_udp` | №5. TCP та UDP, iperf, MTBF-тест, навантаження UDP-трафіком | `reports/Lab5_TCP_UDP_report.docx` |
| `lab6_osi_http` | №6. Модель OSI, інкапсуляція, сеанс HTTP | `reports/Lab6_OSI_HTTP_report.docx` |
| `lab8_part1` | №8, ч. 1. Python: subprocess, re, парсер iperf3 | `reports/Lab8_Part1_report.docx` |
| `lab8_part2` | №8, ч. 2. pytest, фікстури, paramiko (SSH) | `reports/Lab8_Part2_report.docx` |

Вміст каталогу лабораторної:
- `run.sh` – скрипт, що відтворює експеримент (запуск: `sudo ./run.sh`);
- `shots/` – текстові журнали виконання команд;
- `img/` – скриншоти, використані у звіті;
- `pcap/` – файли захоплення трафіку (відкриваються у Wireshark);
- `conf/` – конфігураційні файли (dhcpd.conf тощо);
- `report.js` – генерація звіту (docx).

Стенд: вузли PC1, PC2 та роутер – мережні простори імен Linux (Ubuntu 24.04) з'єднані віртуальними Ethernet-каналами; трафік захоплено tshark (Wireshark 4.2.2).
