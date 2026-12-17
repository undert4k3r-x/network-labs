#!/usr/bin/env python3
"""Рендер текстових виводів (shots/*.txt) у PNG у вигляді вікна терміналу.
Перший рядок файлу: '#title: <заголовок вікна>'. Використання: shot.py <каталог_з_shots> <каталог_img>"""
import sys,os,re,textwrap,glob
from PIL import Image,ImageDraw,ImageFont
FONT='/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf'
f=ImageFont.truetype(FONT,15); fb=ImageFont.truetype(FONT.replace('Mono.ttf','Mono-Bold.ttf'),15)
cw=f.getlength('M'); LH=20; COLS=int(os.environ.get('COLS',112))
def color(l):
    s=l.strip()
    if s.startswith('$') or re.match(r'^\[[\w-]+\]\$',s) or s.startswith('#') : return (130,255,130)
    if re.search(r'\bARP\b',l): return (255,214,120)
    if re.search(r'\b(DHCP|BOOTP)\b',l): return (190,170,255)
    if re.search(r'\bDNS\b',l): return (120,220,255)
    if re.search(r'\bHTTP\b',l): return (150,255,150)
    if re.search(r'\bICMP\b',l): return (255,160,230)
    if re.search(r'\b(TCP|UDP)\b',l) and re.search(r'^\s*\d+\s+[\d.]+',l): return (170,200,255)
    if re.search(r'(?i)error|fail|no free leases|unreachable|100% packet loss|No DHCPOFFERS|FAILED|Traceback|assert',l): return (255,120,120)
    return (220,220,220)
def render(src,dst):
    L=open(src,encoding='utf-8').read().rstrip('\n').split('\n')
    title='terminal'
    if L and L[0].startswith('#title:'): title=L[0][7:].strip(); L=L[1:]
    rows=[]
    for l in L:
        l=l.replace('\t','    ').replace('\x1b','')
        w=textwrap.wrap(l,COLS,subsequent_indent='      ',replace_whitespace=False,drop_whitespace=False,break_long_words=True) or ['']
        rows+=[(x,color(l)) for x in w]
    W=int(cw*COLS)+36; H=len(rows)*LH+64
    im=Image.new('RGB',(W,H),(24,26,31)); d=ImageDraw.Draw(im)
    d.rectangle([0,0,W,32],fill=(52,56,66))
    for i,c in enumerate([(255,95,86),(255,189,46),(39,201,63)]): d.ellipse([14+i*22,10,26+i*22,22],fill=c)
    d.text((90,7),title,font=f,fill=(200,205,215))
    for i,(x,c) in enumerate(rows): d.text((18,46+i*LH),x,font=f,fill=c)
    im.save(dst)
    return im.size
if __name__=='__main__':
    sd,idir=sys.argv[1],sys.argv[2]; os.makedirs(idir,exist_ok=True)
    for p in sorted(glob.glob(sd+'/*.txt')):
        n=os.path.basename(p)[:-4]; print(n,render(p,f'{idir}/{n}.png'))
