#!/usr/bin/env python3
"""Photographs the real app in a simulator while a draft goes by. Runs on the Mac runner; see look.yml.

    python3 Tools/look.py <simulator id> <folder for the pictures>
"""
import json, subprocess, sys, threading, time, urllib.request
SIM, OUT = sys.argv[1], sys.argv[2]; URL = "http://127.0.0.1:8080"; n = 0
def post(path, body): return json.loads(urllib.request.urlopen(urllib.request.Request(URL + path, json.dumps(body).encode()), timeout=10).read())
def host(**m): return post("/host", m)
def state(key=None):
    try: return json.loads(urllib.request.urlopen(URL + "/state" + (f"?key={key.ljust(20, 'x')}" if key else ""), timeout=10).read())
    except TimeoutError:
        # The app's main thread is stuck. Say where.
        r = subprocess.run(["sample", "DraftNight", "2", "-mayDie"], capture_output=True, text=True); print("STUCK\n" + "\n".join(r.stdout.splitlines()[:140]), flush=True)
        return json.loads(urllib.request.urlopen(URL + "/state", timeout=90).read())
def do(friend, **m): return post("/do", {"key": friend.ljust(20, "x"), "msg": m})
def busy(name):
    """A picture took too long. Is it the app, or the simulator? Say who's working, and whether the app still answers."""
    began = time.time(); state(); print(f"{name}: no picture after 30 seconds. The app answered in {time.time() - began:.2f}s. Busiest:", flush=True)
    print("\n".join(subprocess.run(["ps", "-Aro", "%cpu,time,comm"], capture_output=True, text=True).stdout.splitlines()[:9]), flush=True)
    for who in ["DraftNight", "backboardd"]:
        r = subprocess.run(["sample", who, "1", "-mayDie"], capture_output=True, text=True).stdout.splitlines(); print(who + "\n" + "\n".join(r[:45]), flush=True)
lit = None
def shot(name):
    """The Duo has two screens, and only one is lit."""
    global n, lit; n += 1; file = f"{OUT}/{n:02d}-{name}.png"
    for display in [lit] if lit is not None else ["", "1", "2", "3", "internal", "external"]:
        try: r = subprocess.run(["xcrun", "simctl", "io", SIM, "screenshot"] + ([f"--display={display}"] if display else []) + [file], capture_output=True, text=True, timeout=30)
        except subprocess.TimeoutExpired: busy(name); continue
        if r.returncode == 0: lit = display; print("took", file, "display", display or "default", flush=True); return
    print("no picture of", name, flush=True)
def line(name):
    r = urllib.request.urlopen(URL + "/events?key=" + name.ljust(20, "x"), timeout=600)
    while r.read(256): pass
def until(f, why, t=40):
    end = time.time() + t
    while time.time() < end:
        try:
            v = f()
            if v: return v
        except OSError: pass
        time.sleep(.2)
    shot("stuck"); raise SystemExit("Timed out: " + why)
until(lambda: state(), "the app's server", 60); time.sleep(2); shot("room-empty")
friends = ["Jess", "Marcus", "Dana"]
for f in friends: assert do(f, t="join", name=f)["ok"]; threading.Thread(target=line, args=(f,), daemon=True).start()
# The room votes on a topic, on the setup screen and everyone's phones.
assert host(t="poll")["ok"]; time.sleep(1.5); shot("room-vote")
for f in friends: do(f, t="ballot", n=1)
until(lambda: (state().get("poll") or {}).get("winner") is not None, "the topic vote", 30); time.sleep(1); shot("room-voted"); time.sleep(5.5)
host(t="setup", topic="Best snacks", clock=45, rounds=2, prep=60, trades=True); time.sleep(1.5); shot("room-full")
me = next(p for p in state()["players"] if p.get("host")); print("This phone is", me["name"]); assert len(state()["players"]) == 4
assert host(t="start")["ok"]; time.sleep(1); shot("start"); time.sleep(2); shot("order")
# Big-board time: friends line things up and get ready. This phone's commish starts it.
until(lambda: state()["phase"] == "prep", "big-board time", 20)
for f, l in zip(friends, [["Doritos", "Oreos"], ["Cheez-Its"], []]): do(f, t="queue", list=l); do(f, t="ready")
time.sleep(1.5); shot("big-board"); host(t="skip")
s = state(); who = {p["id"]: p["name"] for p in s["players"]}; began = time.time(); taken = iter(["Popcorn", "Oreos", "Takis", "Pretzels", "Goldfish", "Cashews", "Hummus", "Pistachios"]); seen = set()
while True:
    s = state()
    if s["phase"] == "vote": break
    if s["phase"] != "clock": time.sleep(.2); continue
    i, up = s["cur"], who[s["up"]]; time.sleep(1.2)
    if i >= 4 and "trade" not in seen:
        # Jess offers this phone a trade, and Marcus and Dana make one the TV breaks in with.
        seen.add("trade"); k = s["picks"]; first = lambda name: next(j for j, x in enumerate(k) if who[x["p"]] == name)
        print("offer", do("Jess", t="offer", give=first("Jess"), get=first(me["name"])), "trade", do("Marcus", t="offer", give=first("Marcus"), get=first("Dana")), flush=True)
        o = state("Dana")["offers"]; print("answer", do("Dana", t="answer", id=o[0]["id"], yes=True), flush=True); time.sleep(1)
        if up != me["name"]: shot("trade-offer")
    if up == me["name"]: shot("my-turn") if "mine" not in seen else None; seen.add("mine")          # and let the clock run out
    else:
        if "wait" not in seen: shot("waiting"); seen.add("wait")
        # A slow picture can outlast the clock. Then the pick went in by itself, which is fine too.
        r = do(up, t="pick", text=next(taken), sure=True)
        if not r["ok"]: print("pick", i, r, flush=True)
    until(lambda: (lambda x: x["cur"] > i or x["phase"] == "reveal" and x["cur"] == i)(state()), "the pick", 60); time.sleep(2.6)
    if up != me["name"] and "grade" not in seen: shot("grade"); seen.add("grade")
    for f in friends:
        if f != up: do(f, t="grade", i=i, g=3)
    if i >= 4 and "news" not in seen: seen.add("news"); until(lambda: state()["phase"] == "trade" or state()["cur"] > i + 1, "the trade", 30); time.sleep(2); shot("trade-news")
    until(lambda: state()["phase"] not in ("reveal", "trade"), "the next pick", 20); assert len(seen) < 99 and time.time() - began < 600
time.sleep(1.5); shot("vote")
for f in friends: do(f, t="vote", id=me["id"] if f != "Jess" else next(k for k, v in who.items() if v == "Dana"))
host(t="skip"); time.sleep(2); shot("counting"); time.sleep(7); shot("champion"); time.sleep(6); shot("champion-later"); host(t="again"); time.sleep(1.5); shot("room-again")
