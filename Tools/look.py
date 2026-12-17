#!/usr/bin/env python3
"""Photographs the real app in a simulator while a draft goes by. Runs on the Mac runner; see look.yml.

    python3 Tools/look.py <simulator id> <folder for the pictures>
"""
import json, subprocess, sys, threading, time, urllib.request
SIM, OUT = sys.argv[1], sys.argv[2]; URL = "http://127.0.0.1:8080"; n = 0
def post(path, body): return json.loads(urllib.request.urlopen(urllib.request.Request(URL + path, json.dumps(body).encode()), timeout=10).read())
def host(**m): return post("/host", m)
def state(): return json.loads(urllib.request.urlopen(URL + "/state", timeout=10).read())
def do(name, **m): return post("/do", {"key": name.ljust(20, "x"), "msg": m})
def shot(name):
    """The Duo has two screens, so this tries each one and keeps whatever is lit."""
    global n; n += 1; kept = 0
    for display in ["", "internal", "external", "1", "2", "3"]:
        file = f"{OUT}/{n:02d}-{name}{'-' + display if display else ''}.png"
        r = subprocess.run(["xcrun", "simctl", "io", SIM, "screenshot"] + ([f"--display={display}"] if display else []) + [file], capture_output=True, text=True)
        if r.returncode == 0: kept += 1; break
        if n == 1: print(display or "default", r.stderr.strip()[:300])
    if not kept and n == 1: print(subprocess.run(["xcrun", "simctl", "io", SIM, "enumerate"], capture_output=True, text=True).stdout[:3500])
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
host(t="setup", topic="Best snacks", clock=15, rounds=2); time.sleep(1.5); shot("room-full")
me = next(p for p in state()["players"] if p.get("host")); print("This phone is", me["name"]); assert len(state()["players"]) == 4
assert host(t="start")["ok"]; time.sleep(2.5); shot("order")
s = state(); who = {p["id"]: p["name"] for p in s["players"]}; taken = iter(["Popcorn", "Oreos", "Takis", "Pretzels", "Goldfish", "Cashews", "Hummus", "Pistachios"]); seen = set()
while True:
    s = state()
    if s["phase"] == "vote": break
    if s["phase"] != "clock": time.sleep(.2); continue
    i, up = s["cur"], who[s["up"]]; time.sleep(1.2)
    if up == me["name"]: shot("my-turn") if "mine" not in seen else None; seen.add("mine")          # and let the clock run out
    else:
        if "wait" not in seen: shot("waiting"); seen.add("wait")
        assert do(up, t="pick", text=next(taken), sure=True)["ok"]
    until(lambda: state()["phase"] == "reveal" and state()["cur"] == i, "the pick", 22); time.sleep(2.6)
    if up != me["name"] and "grade" not in seen: shot("grade"); seen.add("grade")
    for f in friends:
        if f != up: do(f, t="grade", i=i, g=3)
    until(lambda: state()["phase"] != "reveal", "the next pick", 15)
time.sleep(1.5); shot("vote")
for f in friends: do(f, t="vote", id=me["id"] if f != "Jess" else next(k for k, v in who.items() if v == "Dana"))
host(t="skip"); time.sleep(2.5); shot("champion"); host(t="again"); time.sleep(1.5); shot("room-again")
