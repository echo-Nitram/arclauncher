import math,random
W,H=1280,720
SOL=True
PAL={
'amanecer':dict(sky=['#6f8fa6','#a9a9ad','#e0b3a0','#f2c9a0','#f8dfb4'],sun='#fff1cf',sea=['#8fa3a8','#76909a','#5d7b88'],glint='#f8dfb4',far='#7f8492',mid='#5a6478',near='#2b3444',wall='#c08f86',wall2='#9a6f6b',ground='#33303f',leaf='#2f4a4a',trunk='#4a3f45',win=None,lit='#d8a48f',shade='#a8756b',lamp='#f4e6c8'),
'dia':dict(sky=['#3f8fb5','#5fa9c6','#86c2d3','#aed7da','#d6e8dc'],sun='#fff6dc',sea=['#3d8ea3','#2f7c94','#256b84'],glint='#d6e8dc',far='#8fb0b8',mid='#5f8798',near='#24485a',wall='#d9a294',wall2='#b57f74',ground='#2f4654',leaf='#1f5a4c',trunk='#5a4a42',win=None,lit='#ecd2ae',shade='#c79e7c',lamp='#f7efda'),
'atardecer':dict(sky=['#3a3560','#7a3f6b','#c4525a','#ec7c4b','#f8b45c'],sun='#ffe3a0',sea=['#b8585a','#8c4662','#5b3a60'],glint='#ffcf85',far='#8a4560',mid='#5a3357',near='#2a1f3d',wall='#a85a5c',wall2='#7b4152',ground='#221a33',leaf='#231c38',trunk='#2a1f3d',win='#ffd58a',lit='#c9695a',shade='#7d3f55',lamp='#ffe3a0'),
'noche':dict(sky=['#0d1630','#131f42','#1b2b54','#263a66','#34497a'],sun='#f3ead0',sea=['#1c2f55','#172748','#121f3b'],glint='#8fa3cf',far='#22335c',mid='#1a284a',near='#0b1226',wall='#4a4563',wall2='#363250',ground='#0a1020',leaf='#0e1a2c',trunk='#0b1226',win='#f2c879',lit='#39476f',shade='#222f54',lamp='#ffe2a0'),
}
def band(y,c,amp,seed,H2=720):
    r=random.Random(seed); pts=[]; n=6
    d=f'M0 {y+r.uniform(-amp,amp):.0f}'
    for i in range(n):
        x0=W*i/n; x1=W*(i+1)/n
        d+=f' Q{(x0+x1)/2:.0f} {y+r.uniform(-amp,amp)*1.6:.0f} {x1:.0f} {y+r.uniform(-amp,amp)*.5:.0f}'
    return f'<path d="{d} V{H2} H0Z" fill="{c}"/>'
def sky(p,h,seed=3):
    s=f'<rect width="{W}" height="{H}" fill="{p["sky"][0]}"/>'
    ys=[h*.26,h*.47,h*.66,h*.83]
    for y,c,k in zip(ys,p['sky'][1:],range(4)): s+=band(y,c,13-2*k,seed+k)
    return s
def stars(p,h,t):
    if t!='noche' or not SOL: return ''
    r=random.Random(9); return ''.join(f'<circle cx="{r.uniform(20,1260):.0f}" cy="{r.uniform(60,h*.7):.0f}" r="{r.choice([1,1.3,1.8])}" fill="#dfe6ff" opacity="{r.uniform(.4,.9):.2f}"/>' for _ in range(46))
def palm(x,y,h,p,lean=0,s=1.0):
    tx,ty=x+lean,y-h; c=p['leaf']
    o=f'<path d="M{x-6*s} {y} Q{x-2*s+lean*.35} {y-h*.5} {tx-3*s} {ty} L{tx+3*s} {ty} Q{x+5*s+lean*.45} {y-h*.5} {x+6*s} {y}Z" fill="{p["trunk"]}"/>'
    for a,l,dr in [(-172,78,46),(-150,82,34),(-122,70,14),(-92,58,2),(-60,70,14),(-30,82,34),(-8,78,46),(-190,60,58),(10,60,58)]:
        r=math.radians(a); l*=s; ex,ey=tx+math.cos(r)*l,ty+math.sin(r)*l*.62+dr*s
        mx,my=tx+math.cos(r)*l*.55,ty+math.sin(r)*l*.75-8*s
        o+=f'<path d="M{tx:.1f} {ty:.1f} Q{mx:.1f} {my-9*s:.1f} {ex:.1f} {ey:.1f} Q{mx:.1f} {my+13*s:.1f} {tx:.1f} {ty:.1f}Z" fill="{c}"/>'
    return o+f'<circle cx="{tx}" cy="{ty}" r="{6*s}" fill="{c}"/>'
def lamp(x,y,h,p,t,col=None):
    col=col or p['near']; g=''
    if t in('noche','atardecer'): g=f'<circle cx="{x}" cy="{y-h-9}" r="26" fill="{p["lamp"]}" opacity=".16"/>'
    return g+f'<rect x="{x-2}" y="{y-h}" width="4" height="{h}" fill="{col}"/><rect x="{x-6}" y="{y-8}" width="12" height="8" fill="{col}"/><path d="M{x-7} {y-h} h14 l-3 -4 h-8z" fill="{col}"/><circle cx="{x}" cy="{y-h-10}" r="8" fill="{p["lamp"]}"/>'
def gulls(p,pts):
    if p is PAL['noche']: return ''
    return ''.join(f'<path d="M{x-13*k} {y-3*k} Q{x-6*k} {y-9*k} {x} {y} Q{x+6*k} {y-9*k} {x+13*k} {y-3*k}" fill="none" stroke="{p["near"]}" stroke-width="{2.4*k}" stroke-linecap="round"/>' for x,y,k in pts)
def windows(x,y,w,h,p,seed,dx=13,dy=17,ww=5,wh=8,dens=.5,day=None):
    r=random.Random(seed); o=''; c=p['win'] or day
    if not c: return ''
    yy=y+10
    while yy<y+h-wh-4:
        xx=x+8
        while xx<x+w-ww-5:
            if r.random()<(dens if p['win'] else .95): o+=f'<rect x="{xx:.0f}" y="{yy:.0f}" width="{ww}" height="{wh}" fill="{c}"/>'
            xx+=dx
        yy+=dy
    return o
def disc(p,x,y,r,t):
    if not SOL: return ''
    o=f'<circle cx="{x}" cy="{y}" r="{r}" fill="{p["sun"]}"/>'
    if t=='noche': o+=f'<circle cx="{x-14}" cy="{y-10}" r="7" fill="#d9cfb2"/><circle cx="{x+14}" cy="{y+12}" r="10" fill="#d9cfb2"/><circle cx="{x+8}" cy="{y-18}" r="4" fill="#d9cfb2"/>'
    return o
def sea(p,h,cx,seed=5,bottom=720):
    o=f'<rect x="0" y="{h}" width="{W}" height="{H-h}" fill="{p["sea"][0]}"/>'+band(h+34,p['sea'][1],5,seed)+band(h+76,p['sea'][2],6,seed+1)
    r=random.Random(seed)
    for i in range(9 if SOL else 0):
        y=h+8+i*12; w=max(20,150-i*9+r.uniform(-26,26)); o+=f'<rect x="{cx-w/2+r.uniform(-16,16):.0f}" y="{y}" width="{w:.0f}" height="4" rx="2" fill="{p["glint"]}" opacity="{.85-.07*i:.2f}"/>'
    for i in range(12):
        x=r.uniform(20,1240); y=r.uniform(h+14,h+112); o+=f'<rect x="{x:.0f}" y="{y:.0f}" width="{r.uniform(26,80):.0f}" height="2.5" rx="1.2" fill="{p["glint"]}" opacity=".28"/>'
    return o
def sitting(x,y,c,flip=1,mate=False):
    f=flip; o=f'<circle cx="{x}" cy="{y-45}" r="8" fill="{c}"/><path d="M{x-9*f} {y} Q{x-13*f} {y-32} {x} {y-36} Q{x+9*f} {y-33} {x+9*f} {y-14} L{x+26*f} {y-12} L{x+28*f} {y+22} L{x+20*f} {y+22} L{x+18*f} {y-2} Z" fill="{c}"/>'
    if mate: o+=f'<path d="M{x+4*f} {y-28} L{x+20*f} {y-24} L{x+19*f} {y-19} L{x+3*f} {y-20}Z" fill="{c}"/><rect x="{x+18*f-4}" y="{y-31}" width="8" height="9" rx="3" fill="{c}"/><rect x="{x+38*f-5}" y="{y-24}" width="10" height="24" rx="3" fill="{c}"/>'
    return o
def fisher(x,y,c):
    return f'<circle cx="{x}" cy="{y-70}" r="8" fill="{c}"/><path d="M{x-9} {y-72} h18 l5 -3 h-24z" fill="{c}"/><path d="M{x-10} {y-60} Q{x} {y-66} {x+10} {y-60} L{x+9} {y-30} L{x+7} {y} L{x+1} {y} L{x} {y-26} L{x-2} {y} L{x-8} {y}Z" fill="{c}"/><path d="M{x-6} {y-54} L{x-26} {y-44} L{x-25} {y-39} L{x-5} {y-46}Z" fill="{c}"/><path d="M{x-14} {y-40} Q{x-60} {y-100} {x-118} {y-112}" fill="none" stroke="{c}" stroke-width="2.6"/><path d="M{x-118} {y-112} Q{x-132} {y-60} {x-134} {y-6}" fill="none" stroke="{c}" stroke-width="1" opacity=".7"/>'
def rambla(t):
    p=PAL[t]; h=318; o=sky(p,h)+stars(p,h,t)
    sx,sy=(860,h-14) if t in('atardecer','amanecer') else (820,120)
    o+=disc(p,sx,sy,64 if t in('atardecer','amanecer') else 42,t)
    r=random.Random(21); x=690
    far=''
    while x<1290:
        w=r.randint(20,42); hh=10+max(0,(x-690))*.10+r.uniform(0,34); far+=f'<rect x="{x}" y="{h-hh:.0f}" width="{w+1}" height="{hh+2:.0f}" fill="{p["far"]}"/>'; x+=w
    r=random.Random(4); x=948; mid=''
    while x<1290:
        w=r.randint(28,50); hh=34+(x-948)*.26+r.uniform(0,56); mid+=f'<rect x="{x}" y="{h+6-hh:.0f}" width="{w+1}" height="{hh:.0f}" fill="{p["mid"]}"/>'+windows(x,h+6-hh,w,hh,p,x,dens=.45); x+=w+r.choice([0,0,3])
    o+=far+sea(p,h,sx)+mid+f'<path d="M930 {h+6} Q1100 {h+2} 1280 {h+4} V{h+34} Q1100 {h+18} 930 {h+6}Z" fill="{p["mid"]}"/>'
    yw=412
    o+=f'<path d="M0 {yw} H1280 V{yw+13} H0Z" fill="{p["wall"]}"/><path d="M0 {yw+13} H1280 V{yw+52} H0Z" fill="{p["wall2"]}"/>'
    for x in range(-20,1290,74): o+=f'<rect x="{x}" y="{yw+13}" width="2" height="39" fill="{p["ground"]}" opacity=".35"/>'
    o+=f'<rect y="{yw+52}" width="{W}" height="300" fill="{p["ground"]}"/>'
    o+=palm(1088,yw+56,262,p,-16,1.12)+palm(1206,yw+58,222,p,14,1.0)
    for x in (560,980): o+=lamp(x,yw+54,150,p,t)
    o+=fisher(772,yw+1,p['near'])+sitting(640,yw+1,p['near'],1,True)+sitting(700,yw+1,p['near'],-1)
    return o+gulls(p,[(560,150,1),(604,176,.7),(690,120,.8)])
def salvo(p,x,b):
    L,S,N=p['lit'],p['shade'],p['near']; o=''
    def block(x0,y0,w,h): return f'<rect x="{x0}" y="{y0}" width="{w}" height="{h}" fill="{L}"/><rect x="{x0+w*.66:.0f}" y="{y0}" width="{w*.34:.0f}" height="{h}" fill="{S}"/>'
    def dome(cx,y,r,k=1.15): return f'<path d="M{cx-r} {y} Q{cx-r} {y-r*k} {cx} {y-r*k*1.25} Q{cx+r} {y-r*k} {cx+r} {y}Z" fill="{S}"/><rect x="{cx-1.5}" y="{y-r*k*1.25-10}" width="3" height="12" fill="{S}"/>'
    o+=block(x,b-196,250,200)
    for cx in (x+16,x+234): o+=block(cx-18,b-232,36,40)+dome(cx,b-232,18)
    for cx in (x+66,x+184): o+=block(cx-13,b-214,26,20)+dome(cx,b-214,13)
    o+=block(x+84,b-300,82,108)
    for cx in (x+90,x+160): o+=block(cx-9,b-316,18,18)+dome(cx,b-316,9)
    o+=block(x+98,b-346,54,48)+block(x+107,b-366,36,22)+dome(x+125,b-366,18,1.3)
    wc=S
    o+=windows(x+2,b-190,248,176,p,1,dx=14,dy=18,ww=6,wh=10,dens=.5,day=wc)+windows(x+86,b-296,80,100,p,2,dx=13,dy=17,ww=5,wh=9,dens=.6,day=wc)+windows(x+98,b-344,54,40,p,3,dx=12,dy=16,ww=5,wh=8,dens=.8,day=wc)
    for y in (b-196,b-300,b-346): o+=''
    o+=f'<rect x="{x-6}" y="{b-198}" width="262" height="6" fill="{S}"/><rect x="{x+80}" y="{b-302}" width="90" height="5" fill="{S}"/><rect x="{x}" y="{b-34}" width="250" height="38" fill="{N}" opacity=".55"/>'
    for i in range(7): o+=f'<path d="M{x+12+i*34} {b+4} v-20 a11 11 0 0 1 22 0 v20z" fill="{p["win"] or N}" opacity="{.85 if p["win"] else .6}"/>'
    return o
def centro(t,sol=True):
    p=PAL[t]; h=430; o=sky(p,h,13)+stars(p,h,t)+(disc(p,742,150 if t in('dia','noche') else 262,46 if t in('dia','noche') else 60,t) if sol else '')
    r=random.Random(8); x=560
    while x<1290:
        w=r.randint(38,70); hh=r.uniform(90,190)
        o+=f'<rect x="{x}" y="{h-hh:.0f}" width="{w+1}" height="{hh+4:.0f}" fill="{p["far"]}"/>'; x+=w
    r=random.Random(5)
    for x,w,hh in [(640,74,150),(716,62,196),(1118,70,214),(1190,100,164)]:
        o+=f'<rect x="{x}" y="{h-hh}" width="{w}" height="{hh+4}" fill="{p["mid"]}"/>'+windows(x,h-hh,w,hh,p,x,dens=.42)
    o+=salvo(p,842,h)
    o+=f'<rect y="{h}" width="{W}" height="300" fill="{p["ground"]}"/><path d="M0 {h} H1280 V{h+9} H0Z" fill="{p["wall2"]}"/>'
    for cx,cy,q in [(600,h-34,1),(662,h-28,.8),(1236,h-36,1.05)]:
        o+=f'<rect x="{cx-3}" y="{cy}" width="6" height="{h-cy+4}" fill="{p["trunk"]}"/><circle cx="{cx}" cy="{cy-14*q}" r="{30*q}" fill="{p["leaf"]}"/><circle cx="{cx-22*q}" cy="{cy-2*q}" r="{21*q}" fill="{p["leaf"]}"/><circle cx="{cx+22*q}" cy="{cy-2*q}" r="{21*q}" fill="{p["leaf"]}"/>'
    o+=palm(806,h+4,176,p,-6,.82)+palm(1132,h+6,196,p,8,.88)
    for x in (540,730,1186): o+=lamp(x,h+4,92,p,t)
    c=p['near']
    o+=f'<path d="M866 {h+22} v-26 q0 -8 9 -8 h96 q12 0 16 12 l5 22z" fill="{p["wall"]}"/><path d="M876 {h-4} h22 v11 h-22z M904 {h-4} h22 v11 h-22z M932 {h-4} h22 v11 h-22z M960 {h-4} h12 q6 0 8 11 h-20z" fill="{p["win"] or p["sky"][4]}"/><circle cx="890" cy="{h+22}" r="8" fill="{c}"/><circle cx="966" cy="{h+22}" r="8" fill="{c}"/>'
    return o+gulls(p,[(600,120,.9),(640,142,.65)])
def crane(x,b,k,c,c2):
    o=f'<g fill="none" stroke="{c}" stroke-linecap="square"><path d="M{x-34*k} {b} L{x-26*k} {b-128*k} M{x+34*k} {b} L{x+26*k} {b-128*k}" stroke-width="{8*k}"/><path d="M{x-32*k} {b-44*k} H{x+32*k} M{x-28*k} {b-128*k} H{x+30*k}" stroke-width="{6*k}"/><path d="M{x-32*k} {b-44*k} L{x+27*k} {b-124*k}" stroke-width="{3*k}"/></g>'
    return o+f'<rect x="{x-168*k}" y="{b-142*k}" width="{268*k}" height="{10*k}" fill="{c}"/><path d="M{x-6*k} {b-142*k} L{x+2*k} {b-206*k} L{x+10*k} {b-142*k}Z" fill="{c}"/><path d="M{x+2*k} {b-204*k} L{x-150*k} {b-142*k} M{x+2*k} {b-204*k} L{x+92*k} {b-142*k} M{x+2*k} {b-204*k} L{x-78*k} {b-142*k}" stroke="{c}" stroke-width="{2.4*k}"/><rect x="{x+34*k}" y="{b-160*k}" width="{40*k}" height="{20*k}" fill="{c2}"/><path d="M{x-110*k} {b-132*k} V{b-86*k}" stroke="{c}" stroke-width="{2*k}"/><rect x="{x-128*k}" y="{b-86*k}" width="{36*k}" height="{16*k}" fill="{c2}"/>'
def puerto(t):
    p=PAL[t]; h=336; o=sky(p,h,31)+stars(p,h,t)+disc(p,700,(116 if t in('dia','noche') else 236),44 if t in('dia','noche') else 58,t)
    o+=f'<path d="M430 {h+2} Q560 {h-22} 650 {h-74} Q716 {h-112} 790 {h-76} Q890 {h-24} 1040 {h+2}Z" fill="{p["far"]}"/><path d="M694 {h-98} v-13 h8 v5 h7 v-5 h9 v5 h7 v-5 h8 v13z" fill="{p["far"]}"/><rect x="711" y="{h-124}" width="6" height="14" fill="{p["far"]}"/>'
    if t in('noche','atardecer'): o+=f'<circle cx="714" cy="{h-126}" r="4" fill="{p["lamp"]}"/>'
    o+=sea(p,h,700,17)
    B=['#c4504a','#d98d3f','#3f7d86','#d9c08a'] if t!='noche' else ['#6b3a4a','#7a5a45','#2c5068','#6d6a72']
    red='#b8443f' if t!='noche' else '#5a2f42'
    r=random.Random(2)
    for row in range(3):
        for i in range(9-row*2):
            o+=f'<rect x="{826+row*34+i*34}" y="{h+16-row*18}" width="32" height="16" fill="{r.choice(B)}"/>'
    o+=f'<rect x="1140" y="{h-44}" width="58" height="80" fill="{p["lamp"] if t!="noche" else p["lit"]}"/><rect x="1148" y="{h-62}" width="34" height="20" fill="{p["lamp"] if t!="noche" else p["lit"]}"/><rect x="1186" y="{h-84}" width="16" height="42" fill="{red}"/>'+windows(1140,h-46,58,60,dict(p,win=p['win'] or p['mid']),6,dx=12,dy=16,dens=.9)
    o+=f'<path d="M772 {h+32} H1226 L1204 {h+78} H812 Q784 {h+62} 772 {h+32}Z" fill="{p["near"]}"/><path d="M797 {h+62} H1212 L1204 {h+78} H812Z" fill="{red}"/>'
    q=h+92
    o+=f'<rect y="{q}" width="{W}" height="12" fill="{p["wall"]}"/><rect y="{q+12}" width="{W}" height="400" fill="{p["ground"]}"/>'
    o+=crane(1010,q+2,1.18,p['mid'],p['wall2'])+crane(1230,q+4,1.3,p['near'],p['wall'])
    for x in range(560,800,60): o+=f'<path d="M{x} {q} v-8 q0 -5 7 -5 t7 5 v8z" fill="{p["near"]}"/>'
    o+=lamp(600,q+4,118,p,t)
    return o+gulls(p,[(520,170,1),(566,192,.75),(860,96,.7)])
def rain(p,seed=1,n=150):
    r=random.Random(seed); o=f'<rect width="{W}" height="{H}" fill="#24384a" opacity=".38"/>'
    for cx,cy,k in [(330,84,1.05),(640,104,1.3),(1010,78,1.0)]:
        c='#5b7486'; o+=f'<g fill="{c}" opacity=".9"><circle cx="{cx}" cy="{cy}" r="{44*k}"/><circle cx="{cx-58*k}" cy="{cy+16*k}" r="{32*k}"/><circle cx="{cx+60*k}" cy="{cy+14*k}" r="{36*k}"/><rect x="{cx-92*k}" y="{cy+16*k}" width="{188*k}" height="{32*k}" rx="{16*k}"/></g>'
    for _ in range(n):
        x,y,l=r.uniform(0,1330),r.uniform(90,460),r.uniform(16,30); o+=f'<path d="M{x:.0f} {y:.0f} l{-l*.34:.0f} {l:.0f}" stroke="#d5e4ea" stroke-width="2" stroke-linecap="round" opacity="{r.uniform(.3,.65):.2f}"/>'
    return o
def svg(b): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">{b}</svg>'

TINT={'amanecer':('#4a5666',.34,'#8d8f98'),'dia':('#24384a',.30,'#6d8696'),'atardecer':('#2c2440',.34,'#6a4664'),'noche':('#070c1a',.25,'#24335a')}
CL={'rambla':[(560,92,1.05),(820,120,1.3),(1130,92,1.0)],'centro':[(400,84,1.0),(640,112,1.25),(1090,86,.95)],'puerto':[(480,96,1.0),(760,118,1.3),(1080,92,1.05)]}
def nublado(b,t,pl):
    c0,a,c=TINT[t]; o=f'<rect width="{W}" height="{H}" fill="{c0}" opacity="{a}"/>'
    for cx,cy,k in CL[pl]:
        o+=f'<g fill="{c}"><circle cx="{cx}" cy="{cy}" r="{44*k}"/><circle cx="{cx-58*k}" cy="{cy+16*k}" r="{32*k}"/><circle cx="{cx+60*k}" cy="{cy+14*k}" r="{36*k}"/><rect x="{cx-92*k}" y="{cy+16*k}" width="{188*k}" height="{32*k}" rx="{16*k}"/></g>'
    return b+o
if __name__=='__main__':
    import subprocess,os
    from PIL import Image
    out=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','assets','city'); os.makedirs(out,exist_ok=True)
    for j,sol in enumerate((True,False)):
        SOL=sol
        for i,(nm,pl) in enumerate((('rambla',rambla),('centro',centro),('puerto',puerto))):
            for k,t in enumerate(PAL):
                b=pl(t); b=b if sol else nublado(b,t,nm)
                open('/tmp/t.svg','w').write(svg(b)); subprocess.run(['rsvg-convert','-o','/tmp/t.png','/tmp/t.svg'],check=True)
                m=Image.open('/tmp/t.png').convert('RGB'); m.save(f'{out}/{nm}_{t}{"" if sol else "_nublado"}.jpg',quality=90,subsampling=0,optimize=True)
