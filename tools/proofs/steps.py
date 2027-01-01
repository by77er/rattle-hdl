#!/usr/bin/env python3
"""steps.py TRIAL_OUTPUT FUNCTION [moves|shows|starts|grows]: the lets that give what each circuit step says.

moves: from `follows : Follows c now next`; shows: from `settled : Settled c now`; starts: from `starts : Starts c now`;
grows: to_STEP : Extends (the circuit after STEP) (the last one), and `grown` from the first."""
import re,sys
text=open(sys.argv[1]).read(); fn=sys.argv[2]
i=text.index("error: `%s`"%fn); j=text.index("if a goal is false",i)
body=text[i:j]
steps=[]
for line in body.split("\n"):
    m=re.match(r"\s+([a-zA-Z_][\w-]*) : \{ result : (.*)",line)
    if not m: continue
    name,rest=m.groups()
    where=rest.split("where ")[-1]
    kind="expr" if rest.startswith("expr-Expr-Value") else ("circuit" if "Extends" in rest.split("where")[0] else "other")
    steps.append((name,kind,rest,where))
exprs={n for n,k,_,_ in steps if k=="expr"}
dep={}
for n,k,r,w in steps:
    dep[n]=[x for x in re.findall(r"([a-zA-Z_][\w-]*)\.result\b",w) if x in exprs and x!=n]
order=[n for n,_,_,_ in steps]
def closure(n):
    seen=set(); st=list(dep[n])
    while st:
        x=st.pop()
        if x not in seen: seen.add(x); st+=dep[x]
    return sorted(seen,key=order.index,reverse=True)
circ=[(n,r) for n,k,r,_ in steps if k=="circuit"]
mode=sys.argv[3] if len(sys.argv)>3 else "moves"
out=[]
safe=lambda n:n.replace("-","_")
if mode.startswith("signals"):
    # signals@STEP: what the signals of earlier steps are in the circuit that STEP is given; `signals`: in the last one
    upto=mode.split("@")[1] if "@" in mode else None
    if upto: circ=circ[:[n for n,_ in circ].index(upto)]
    cur=None
    W=dict((a,b) for a,_,_,b in steps); R=dict((a,b) for a,_,b,_ in steps)
    def arg(n,a):
        m=re.search(r"\b%s = ([\w-]+)\.result"%a,W[n]); return m.group(1) if m and m.group(1) in exprs else None
    def widths(n):
        "the steps whose expressions give the width of n's, n first"
        kind=re.search(r"result ≡ (?:logic|expr)\.(\w+)",R[n]).group(1)
        names={"math":["a"],"invert":["a"],"choose":["then"],"join":["high","low"],"shift":["a"]}.get(kind,[])
        l=[n]
        for a in names:
            x=arg(n,a)
            if x: l+=[y for y in widths(x) if y not in l]
        return l
    def news(n):
        m=re.search(r"new = ([\w.-]+);",W[n]); return "known."+m.group(1)
    CNOW=news(circ[-1][0]) if circ else ""
    for idx in range(len(circ)-1,-1,-1):
        n,r=circ[idx]; S=safe(n)
        if cur: out.append("  let to_%s = %s in"%(S,cur))
        res="known.%s.result%s"%(n,".0" if n.startswith("register") else "")
        bits="known.%s.ensures.at.1"%n
        lift=lambda fn,e: e if cur is None else "%s to_%s (%s)"%(fn,S,e)
        if " fits :" in r:
            if n.startswith("wire"):
                top=re.search(r"value = ([\w-]+)\.result",W[n])
                rs=widths(top.group(1)) if top else []
                out.append("  let bits_%s = %s in"%(S,"rw (%s) at %s"%(", ".join("known.%s.ensures.value"%x for x in rs),bits) if rs else bits))
            else: out.append("  let bits_%s = %s in"%(S,bits))
            out.append("  let has_%s : signal_bits %s %s.index ≡ some %s.bits = %s ∙ ap some (sym (%s)) in"%(S,CNOW,res,res,"("+lift("still_signal","known.%s.ensures.fits"%n)+")",bits))
        if " drives :" in r:
            out.append("  let same_%s = known.%s.ensures.next.0 ∙ sym known.%s.ensures.at.0 in"%(S,n,n))
            out.append("  let reg_%s = %s in"%(S,lift("still_register","known.%s.ensures.drives"%n)))
        g="known.%s.ensures.grows"%n
        cur=g if cur is None else "extends_trans %s to_%s"%(g,S)
    print("\n".join(out)); sys.exit()
if mode.startswith("close@"):
    # close@STEP: signals@STEP, the rewriting of its expression, and grind with those facts only
    n=mode.split("@")[1]
    import subprocess
    lets=subprocess.run(["python3",sys.argv[0],sys.argv[1],fn,"signals@"+n],capture_output=True,text=True,check=True).stdout
    facts=[x for x in re.findall(r"let ((?:bits|has|reg|same)_\w+)",lets)]
    print(lets.rstrip()); ex=", ".join("known.%s.ensures.value"%x for x in closure(n))
    extra=(", "+", ".join(sys.argv[4:])) if sys.argv[4:] else ""
    print("  rw (%s) (grind only (%s%s))"%(ex,", ".join(facts),extra)); sys.exit()
if mode.startswith("value@"):
    # value@STEP: the rewriting of a drive's expression
    n=mode.split("@")[1]
    print("  rw (%s)"%", ".join("known.%s.ensures.value"%x for x in closure(n))); sys.exit()
if mode=="names":
    for n,_ in circ:
        if n.startswith("register"):
            out.append("  let same_%s = known.%s.ensures.next.0 ∙ sym known.%s.ensures.at.0 in"%(safe(n),n,n))
            out.append("  let bits_%s = known.%s.ensures.at.1 in"%(safe(n),n))
    print("\n".join(out)); sys.exit()
if mode=="grows":
    cur="extends_refl"
    for idx in range(len(circ)-1,-1,-1):
        n,_=circ[idx]
        if idx<len(circ)-1: out.append("  let to_%s = %s in"%(safe(n),cur))
        g="known.%s.ensures.grows"%n
        cur=g if idx==len(circ)-1 else "extends_trans %s %s"%(g,"to_"+safe(n))
    out.append("  let grown = %s in"%cur)
    print("\n".join(out)); sys.exit()
cur={"moves":"follows","shows":"settled","starts":"starts"}[mode]
carry={"moves":"still_follows","shows":"still_settled","starts":"still_starts"}[mode]
for idx in range(len(circ)-1,-1,-1):
    n,r=circ[idx]; here=cur
    eqs=", ".join("known.%s.ensures.value"%x for x in closure(n))
    wrap=(lambda h: "rw (%s) at (%s)"%(eqs,h)) if eqs else (lambda h:h)
    st="(follows_settled %s)"%here if mode=="moves" else here
    for field in ("holds","shows"):
        if " %s :"%field in r and mode in("moves","shows"):
            out.append("  let %s_%s = %s in"%("is" if field=="holds" else "shows",safe(n),wrap("known.%s.ensures.%s now %s"%(n,field,st))))
    if " moves :" in r and mode=="moves": out.append("  let is_%s = %s in"%(safe(n),wrap("known.%s.ensures.moves now next %s"%(n,here))))
    if " starts :" in r and mode=="starts" and "first = option-Option-make-None" not in dict((a,b) for a,_,_,b in steps)[n]: out.append("  let starts_%s = known.%s.ensures.starts %snow %s in"%(safe(n),n,"_ refl " if n.startswith("register") else "",here))
    if idx>0:
        cur="f%d"%idx
        out.append("  let %s = %s known.%s.ensures.grows %s in"%(cur,carry,n,here))
print("\n".join(out))
