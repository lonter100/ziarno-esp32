#!/usr/bin/env python3
"""Wyrównuje do 4 B cele call0 wołane z innej sekcji (.text <-> .t2): ld odrzuca niewyrównane.
Uruchom, gdy link zgłosi "misaligned call target"; dopisuje `.align 4` przed etykietami w src/*.S."""
import re, subprocess, glob, os, sys
O=os.path.expanduser('~/.platformio/packages/toolchain-xtensa-esp-elf/bin/xtensa-esp32-elf-objdump')
for it in range(10):
    subprocess.run(['make','build/ziarno.o'],capture_output=True)
    lab={};tg=set()
    for sec in ('.text','.t2'):
        d=subprocess.run([O,'-dr','-j',sec,'build/ziarno.o'],capture_output=True,text=True).stdout
        prev=''
        for l in d.splitlines():
            m=re.match(r'^([0-9a-f]{8}) <(.+)>:',l)
            if m: lab[(sec,int(m.group(1),16))]=m.group(2)
            if 'R_XTENSA_SLOT0_OP' in l and 'call0' in prev:
                m=re.search(r'(\.text|\.t2)\+0x([0-9a-f]+)',l)
                if m and m.group(1)!=sec: tg.add((m.group(1),int(m.group(2),16)))
            prev=l
    bad=[lab.get(t,'?%s%x'%t) for t in tg if t[1]%4]
    print(it,bad)
    if not bad: break
    for f in glob.glob('src/*.S'):
        s=open(f).read();o=s
        for l in bad:
            m=re.search(r'(?m)^(.*\S.*)\n(?:\s*(?:#.*)?\n)*%s:'%re.escape(l),s)
            if not m: continue
            p=m.group(1).split('#')[0].strip()
            if not re.match(r'^(\d+:\s*)?(ret|j\s|LEAVE|jx\s|rfe|\.align)',p):
                sys.exit('  %s: kod wpada w etykiete (%r) - dodaj recznie skok przed nia' % (l, p))
            s=re.sub(r'(?m)^%s:'%re.escape(l),'        .align 4                        # cel call0 z innej sekcji\n%s:'%l,s)
        if s!=o: open(f,'w').write(s)
