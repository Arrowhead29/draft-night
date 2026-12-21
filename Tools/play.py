#!/usr/bin/env python3
"""Plays a whole draft with real browsers, the way people would: scan in, type, tap, vote.

    python3 Tools/play.py [players] [rounds] [--url http://localhost:8080] [--webkit] [--shots folder]

Without --url it starts Tools/dev.mjs itself. Along the way one phone reloads, one sleeps through
its turn, one comes back in a new browser, and someone tries a pick that's taken. The room votes on a
topic first, everyone sets a big board and taps Ready, two people trade in round 2, and the winner's
phone makes the picture of the board. --positions plays it with a position for every round.
"""
import argparse, atexit, json, os, random, subprocess, sys, time, urllib.request
from playwright.sync_api import sync_playwright

ap = argparse.ArgumentParser(); ap.add_argument("players", nargs="?", type=int, default=5); ap.add_argument("rounds", nargs="?", type=int, default=3)
ap.add_argument("--url"); ap.add_argument("--webkit", action="store_true"); ap.add_argument("--shots"); ap.add_argument("--seed", type=int, default=1); ap.add_argument("--wide", action="store_true"); ap.add_argument("--positions", action="store_true")
a = ap.parse_args(); random.seed(a.seed); srv = None
if not a.url:
    port = str(8100 + os.getpid() % 800); a.url = f"http://127.0.0.1:{port}"
    srv = subprocess.Popen(["node", os.path.join(os.path.dirname(__file__), "dev.mjs")], env={**os.environ, "PORT": port}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); atexit.register(srv.kill); time.sleep(1)
def get(p): return json.loads(urllib.request.urlopen(a.url + p, timeout=10).read())
def host(**m): return json.loads(urllib.request.urlopen(urllib.request.Request(a.url + "/host", json.dumps(m).encode()), timeout=10).read())
def until(f, why, t=25):
    end = time.time() + t
    while time.time() < end:
        v = f()
        if v: return v
        time.sleep(.08)
    raise SystemExit("Timed out: " + why + "\n" + json.dumps(get("/state"))[:1500])
NAMES = ["Kyle", "Jess", "Marcus", "Dana", "Theo", "Kyle & Amanda", "Wu", "Christopher J."][: a.players]
errors, n = [], 0
def shot(pg, name):
    if a.shots: os.makedirs(a.shots, exist_ok=True); pg.screenshot(path=f"{a.shots}/{name}.png")
with sync_playwright() as p:
    if a.webkit: b = p.webkit.launch()
    else: b = p.chromium.launch(executable_path=os.environ.get("CHROME") or ("/usr/bin/google-chrome" if os.path.exists("/usr/bin/google-chrome") else None))
    size = {"width": 951, "height": 669} if a.wide else {"width": 390, "height": 720}
    def phone(name):
        c = b.new_context(viewport=size, has_touch=True, device_scale_factor=2 if a.shots else 1); pg = c.new_page(); pg.set_default_timeout(15000)
        pg.on("pageerror", lambda e: errors.append(f"{name}: {e}")); pg.goto(a.url + "/"); return pg
    tv = b.new_page(viewport={"width": 1920, "height": 1080}); tv.on("pageerror", lambda e: errors.append(f"TV: {e}")); tv.goto(a.url + "/tv")
    ph = {}
    for i, name in enumerate(NAMES):
        ph[name] = pg = phone(name)
        if i == 0: pg.wait_for_selector("#jform"); shot(pg, "01-join")
        if i == 1: pg.fill("#name", NAMES[0]); pg.click("#jform .go"); pg.wait_for_selector("#jnote:not([hidden])")  # same name twice
        pg.fill("#name", name); pg.click("#jform .go"); pg.wait_for_selector("#room:not([hidden])")
    k = ph[NAMES[0]]; k.click("#swatches button:not([disabled]):not(.on)") if a.players < 8 else None; shot(k, "02-room")
    # The room votes on a topic first. The commish sets one anyway.
    assert host(t="poll")["ok"]
    for name in NAMES: ph[name].wait_for_selector("#pollbox:not([hidden]) #poll button"); ph[name].click(f"#poll button >> nth={NAMES.index(name) % 2}")
    shot(k, "02b-topic-vote"); until(lambda: (get("/state").get("poll") or {}).get("winner") is not None, "the topic vote", 10); time.sleep(.5); shot(k, "02c-topic-picked")
    SLOTS = ["Salty", "Sweet", "Crunchy", "Late night", "Wild card", "Classic", "Spicy", "Cheesy", "Healthy", "Gas station"][: a.rounds]
    host(t="setup", topic="Best snacks", rounds=a.rounds, clock=15, prep=60, trades=True, positions=a.positions, slots=SLOTS if a.positions else None)
    k.wait_for_selector("#early:not([hidden]) #pick"); k.fill("#pick", "Fig Newtons"); k.click("#send"); k.fill("#pick", "Banana"); k.click("#send"); k.wait_for_selector("#list .it >> nth=1"); shot(k, "03-head-start")
    assert host(t="start")["ok"]
    until(lambda: get("/state")["phase"] == "order", "order"); k.wait_for_timeout(900); shot(k, "04-order"); shot(tv, "tv-order")
    # Big-board time: everyone lines things up and taps Ready, which starts it early.
    until(lambda: get("/state")["phase"] == "prep", "big-board time", 20); j = ph[NAMES[1]]; j.wait_for_selector("#ready:not([hidden])"); j.fill("#pick", "Cheez-Its"); j.click("#send"); j.wait_for_selector("#list .it")
    time.sleep(.6); shot(j, "04b-big-board"); shot(tv, "tv-prep")
    for name in NAMES: ph[name].click("#rb")
    until(lambda: get("/state")["phase"] == "clock", "everyone ready starts the picks", 8)
    s = get("/state"); who = {x["id"]: x["name"] for x in s["players"]}; total = s["total"]; N = len(NAMES); assert total == N * a.rounds
    owner = lambda i: who[s["order"][(i % N) if (i // N) % 2 == 0 else N - 1 - i % N]]
    sleeper = owner(N)            # sleeps through the first pick of round 2
    seen, mover = set(), owner(N + 1) if N > 2 else None
    traders = [m for m in NAMES if m not in (owner(N), owner(N + 1))][:2] if N > 3 and a.rounds > 2 else []
    def trade():
        """Two people who aren't up trade their first picks, on their phones, while the clock runs."""
        x, y = traders; st = get("/state"); idx = {m: next(i for i, q in enumerate(st["picks"]) if who[q["p"]] == m) for m in traders}
        ax = ph[x]; ax.click("#t2") if not a.wide else None; ax.click("#board .trade"); ax.locator("#board .team").filter(has_text=y).locator("button.k").first.click(); ax.locator("#board .team button.k").first.click(); shot(ax, "17-trade-offer"); ax.click("#board .deal .yes")
        by = ph[y]; by.wait_for_selector("#deal:not([hidden]) .yes"); shot(by, "18-trade-offered"); by.click("#deal .yes"); ax.click("#t1") if not a.wide else None
        until(lambda: len(get("/state").get("locked", [])) == 2, "the trade agreed", 5); return idx
    for i in range(total):
        st = until(lambda: (lambda x: x if x["phase"] == "clock" and x["cur"] == i else None)(get("/state")), f"pick {i + 1} on the clock", 45)
        if i == N + 1 and traders: shot(tv, "tv-after-trade")
        me = owner(i); pg = ph[me]; assert who[st["up"]] == me, "wrong person on the clock"
        others = [m for m in NAMES if m != me]
        pg.wait_for_selector("#draft.mine"); time.sleep(1)
        if i == 1: shot(pg, "05-on-the-clock"); shot(ph[others[0]], "06-waiting"); shot(tv, "tv-clock")
        if i == 2: ph[others[0]].reload()
        if i == 4 and not srv: urllib.request.urlopen(a.url + "/restart", b"{}"); time.sleep(2.5)  # the app went to the background and came back
        if i == N and N > 1:
            pg.fill("#pick", "Half typed pick")      # goes in by itself when time runs out
            if traders: traded = (trade(), [q["text"] for q in get("/state")["picks"]])
        elif i == N + 1 and N > 2:
            # A new browser: no memory of who it was. The old one has to be gone first.
            pg.context.close(); ph[me] = pg = phone(me); pg.wait_for_selector("#seatlist button", timeout=9000); shot(pg, "07-lost-spot"); pg.click("#seatlist button"); pg.wait_for_selector("#draft.mine"); time.sleep(1); pg.click("#chips button"); pg.click("#send")
        elif i == 3:
            first = get("/state")["picks"][0]["text"]; pg.fill("#pick", "the " + first.upper() + "!"); pg.click("#send"); pg.wait_for_selector("#note:not([hidden])"); shot(pg, "08-taken")
            pg.fill("#pick", first + " Minis"); pg.click("#send"); pg.wait_for_function("document.getElementById('send').textContent.includes('anyway')"); shot(pg, "09-close"); pg.click("#send")
        elif i == 5: pass                              # nothing typed: top of the list, or best available
        elif pg.locator("#list button.x").count(): pg.click("#list button.x"); pg.click("#send")
        else:
            if a.positions and i >= N and pg.locator("#slots .chips button").count() > 1 and i % 2: pg.click("#slots .chips button >> nth=1")
            pg.click(f"#chips button >> nth={random.randrange(3)}"); pg.click("#send")
        st = until(lambda: (lambda x: x if x["phase"] == "reveal" and x["cur"] == i else None)(get("/state")), f"pick {i + 1} in", 22)
        if i == 1: time.sleep(.6); shot(ph[others[0]], "10-pick-is-in")
        for m in others:
            g = ph[m]; g.wait_for_selector("#grades:not([hidden]) button"); 
            if i == 1 and m == others[0]: shot(g, "11-grade")
            g.click(f"#grades button >> nth={random.choice([0, 0, 1, 1, 2, 3])}")
        if i == 1: time.sleep(1.4); shot(ph[others[0]], "12-graded"); shot(tv, "tv-pick")
        if i == N and traders: until(lambda: get("/state")["phase"] == "trade", "the trade on TV", 20); time.sleep(1.6); shot(tv, "tv-trade"); shot(ph[traders[0]], "19-trade-news")
        if i == 2: w = ph[others[-1]]; w.wait_for_selector("#draft:not([hidden]):not(.mine), #draft.mine"); w.fill("#pick", "Kettle corn") if not w.locator("#draft.mine").count() else None; w.click("#send") if not w.locator("#draft.mine").count() else None
    if N > 2:
        until(lambda: get("/state")["phase"] == "vote", "the vote")
        for j, m in enumerate(NAMES):
            v = ph[m]; v.wait_for_selector("#votes button"); 
            if j == 0: shot(v, "13-vote")
            v.click("#votes button >> nth=0")
    s = until(lambda: (lambda x: x if x["phase"] == "champ" else None)(get("/state")), "the champion"); time.sleep(4.5 + .62 * N)
    w = phone("someone watching"); w.wait_for_selector("#watch:not([hidden]), #jform"); shot(w, "16-too-late")
    k = ph[NAMES[0]]; shot(k, "14-champion"); shot(tv, "tv-champ")
    # The picture of the board, for the group chat.
    k.evaluate("navigator.share = undefined; navigator.canShare = undefined"); k.click("#share"); k.wait_for_selector("#sheet:not([hidden]) #shimg", timeout=10000)
    k.wait_for_function("document.getElementById('shimg').naturalWidth === 1080"); shot(k, "20-share"); size_ = k.evaluate("[document.getElementById('shimg').naturalWidth, document.getElementById('shimg').naturalHeight]")
    if a.shots: open(f"{a.shots}/board.png", "wb").write(__import__("base64").b64decode(k.evaluate("new Promise(r => { const c = document.createElement('canvas'), i = document.getElementById('shimg'); c.width = i.naturalWidth; c.height = i.naturalHeight; c.getContext('2d').drawImage(i, 0, 0); r(c.toDataURL('image/png').split(',')[1]); })")))
    k.click("#shclose"); k.click("#t2") if not a.wide else None; shot(k, "15-board")
    texts = [x["text"] for x in s["picks"]]; assert len(texts) == total and all(texts), texts
    assert len({t.lower() for t in texts}) == total, "a pick went twice"
    for pid in s["order"]: assert sum(x["p"] == pid for x in s["picks"]) == a.rounds
    assert "Half typed pick" in texts, "the half-typed pick was lost"
    if a.positions:
        for pid in s["order"]: assert sorted(x["slot"] for x in s["picks"] if x["p"] == pid) == list(range(a.rounds)), "positions filled once each"
    if traders:
        idx, before = traded; x, y = traders
        assert s["picks"][idx[x]]["text"] == before[idx[y]] and s["picks"][idx[y]]["text"] == before[idx[x]], "the trade didn't swap the picks"
        assert who[s["picks"][idx[x]]["via"]] == y, "the traded pick doesn't say where it came from"
    assert 900 < size_[1] < 6000, size_
    if N > 2: assert sum(x["votes"] for x in s["players"]) == N
    host(t="again"); k.wait_for_selector("#room:not([hidden])"); assert len(get("/state")["players"]) == N
    assert not errors, errors
    print(f"{N} players, {a.rounds} rounds{', positions' if a.positions else ''}{', a trade' if traders else ''}{' in WebKit' if a.webkit else ''}: fine. Winner: {[who[w] for w in s['winners']]}"); b.close()
