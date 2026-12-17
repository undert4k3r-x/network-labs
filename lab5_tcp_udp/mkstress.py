import re
def rd(f): return open('stress/'+f).read().splitlines()
for n in ('big','small'):
    cl=rd(f'{n}_client.txt'); sv=rd(f'{n}_server.txt'); mon=rd(f'monitor_{n}.txt')
    ttl='великі пакети: -l 65000 -b 70G, 500 с' if n=='big' else 'малі пакети: -l 1000 -b 3G, 360 с'
    out=[f"#title: Навантаження UDP ({ttl}): клієнт PC2"]+cl[:2]+['...']
    out+=[l for l in cl if re.match(r'\[  1\] (0\.0000-1\.0000|1\.0000-2\.0000) ',l)]+['...']
    body=[l for l in cl if l.startswith('[')]
    out+=body[-5:]+[l for l in cl if l.startswith('# завершення')]
    open(f'shots/12_{n}_client.txt','w').write('\n'.join(out)+'\n')
    s=[f"#title: Навантаження UDP ({n}): звіт iperf-сервера PC1 (втрати, jitter)","[PC1]$ iperf -s -u"]+[l for l in sv if l.startswith('[') or 'Server' in l]
    open(f'shots/13_{n}_server.txt','w').write('\n'.join(s)+'\n')
    blocks=[b for b in re.split(r'(?==== t=)',"\n".join(mon)) if b.strip()]
    pick=blocks[:3]+['...\n']+blocks[-2:]
    open(f'shots/14_{n}_monitor.txt','w').write(f"#title: Навантаження UDP ({n}): моніторинг CPU, пам'яті, ping і HTTP кожні 30 с (фрагмент)\n"+"\n".join("\n".join(pick).splitlines())+'\n')
    t="\n".join(mon)
    rtts=[float(x) for x in re.findall(r'= [\d.]+/[\d.]+/([\d.]+)/',t)]
    codes=re.findall(r'код (\d+)',t); times=[float(x) for x in re.findall(r', ([\d.]+) c',t)]
    free=[float(x) for x in re.findall(r'([\d.]+) free',t)]; idle=[float(x) for x in re.findall(r'([\d.]+) id',t)]
    print(n,len(codes),set(codes),'maxrtt',max(rtts),'maxhttp',max(times),'minfree',min(free),'minidle',min(idle))
