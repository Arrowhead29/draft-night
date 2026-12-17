#!/usr/bin/env python3
"""Plays a draft on the TV page and photographs each moment of the show.

    python3 Tools/film.py "Kyle,Jess,Marcus" "Best snacks" 4 <folder> [noclock,nogrades] ["Pick one|Pick two"] [--webkit]
"""
import json,sys,subprocess,time,urllib.request,os,random
from playwright.sync_api import sync_playwright
PORT=str(8200+os.getpid()%700);R=f'http://127.0.0.1:{PORT}'
def post(p,o): return json.loads(urllib.request.urlopen(urllib.request.Request(R+p,json.dumps(o).encode())).read())
do=lambda k,**m:post('/do',{'key':'k'+k,'msg':m}); host=lambda **m:post('/host',m); st=lambda:json.loads(urllib.request.urlopen(R+'/state?key=tv').read())
WEBKIT='--webkit' in sys.argv;sys.argv=[a for a in sys.argv if a!='--webkit'];HERE=os.path.dirname(os.path.abspath(__file__))
names=sys.argv[1].split(',');topic=sys.argv[2];rounds=int(sys.argv[3]);out=sys.argv[4];opts=sys.argv[5] if len(sys.argv)>5 else '';custom=sys.argv[6].split('|') if len(sys.argv)>6 else None
random.seed(5);srv=subprocess.Popen(['node',HERE+'/dev.mjs'],env={**os.environ,'PORT':PORT},stdout=subprocess.DEVNULL);time.sleep(1)
os.makedirs(out,exist_ok=True)
try:
  with sync_playwright() as p:
    b=p.webkit.launch() if WEBKIT else p.chromium.launch(executable_path='/usr/bin/google-chrome' if os.path.exists('/usr/bin/google-chrome') else None);tv=b.new_page(viewport={'width':1920,'height':1080});errs=[]
    tv.on('pageerror',lambda e:errs.append(str(e)));tv.on('console',lambda m:m.type=='error' and '404' not in m.text and errs.append(m.text))
    tv.goto(R+'/tv');n=[0]
    def shot(t): n[0]+=1;tv.screenshot(path=f'{out}/{n[0]:02d}-{t}.png')
    w=tv.wait_for_timeout
    host(t='setup',topic=topic,rounds=rounds,clock=0 if 'noclock' in opts else 45,grades='nogrades' not in opts)
    for x in names: do(x,t='join',name=x)
    ctx=b.new_page();ctx.goto(R+'/room');ctx.evaluate("ns=>{window.es=ns.map(n=>new EventSource('/events?key=k'+n))}",names)
    w(1800);shot('lobby');host(t='start')
    w(900);shot('open1');w(1300);shot('open2');w(1200);shot('open3');w(len(names)*480+1500);shot('order');host(t='skip');w(1600);shot('clock0')
    s=st();N=s['total'];L=len(names);ids={x['id']:x['name'] for x in s['players']};who=lambda i:ids[s['order'][i%L if (i//L)%2==0 else L-1-i%L]]
    items=custom or [x for t in json.load(open(HERE+'/../DraftNight/Game/topics.json')) if t['name']==topic for x in t['items']]
    tail=['','right now','for real','tonight','somehow','once more','at last','in theory','indeed']
    focus=L+1
    for i in range(N):
        x=who(i)
        if i==focus: w(2600);shot('clock');host(t='pause');w(400);shot('paused');host(t='pause');w(200)
        r=do(x,t='pick',text=(items[i%len(items)]+' '+tail[i//len(items)%9]).strip(),sure=True)
        if not r['ok']: print(i,x,r)
        if i==focus: w(250);shot('in1');w(700);shot('in2');w(700);shot('wipe');w(500);shot('flip');w(1100);shot('card')
        for m in names:
            if m!=x: do(m,t='grade',i=i,g=4 if i==focus else random.choice([4,4,3,3,2,1,4]))
        if i==focus and 'nogrades' not in opts: w(400);shot('grading');w(1900);shot('graded')
        last=(i+1)%L==0
        host(t='skip')
        if last and i<N-1:
            if i//L==1: w(1500);shot('board1');w(1700);shot('board2');w(4600);shot('stand')
            host(t='skip')
    w(1900)
    if st()['phase']=='vote':
        for j,m in enumerate(names[1:-1]): do(m,t='vote',id=[k for k,v in ids.items() if v==names[0 if j%3<2 else -1]][0])
        w(400);shot('vote');host(t='skip');w(2600);shot('count1');w(len(names)*620);shot('count2');w(2900);shot('champ1');w(2400);shot('champ2')
    else: w(1500);shot('done')
    print(st()['phase'],errs);b.close()
finally: srv.kill()
