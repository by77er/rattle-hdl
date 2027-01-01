#!/usr/bin/env python3
# goals.py [WIDTH] [LINES]: from antt's output on stdin, each error's first lines and each goal's conclusion
import sys,re
w=int(sys.argv[1]) if len(sys.argv)>1 else 300; n=int(sys.argv[2]) if len(sys.argv)>2 else 5
mode=None; left=0
for l in sys.stdin:
    l=l.rstrip()[:w]
    if re.match(r'\S+\.antt:\d+:\d+: (goal)',l): print(l); mode="goal"; left=12; continue
    if re.match(r'\S+\.antt:\d+:\d+: (note|warning)',l) or re.match(r'\S+\.antt: ',l): mode=None; continue
    if re.match(r'\S+\.antt:\d+:\d+:',l): print(l); mode="err"; left=n; continue
    if mode=="goal" and l.startswith("  ⊢"): mode="show"
    if mode in("show","err") and left>0 and 'computes no further' not in l: print(l); left-=1
