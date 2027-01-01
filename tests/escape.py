#!/usr/bin/env python3
"""Runs tests/escape.gd on many seeds and adds it up. Not part of run.sh.

  tests/escape.py FILE [--seeds 36] [--levels 012] [--who watch,sprint,walk,careful] [--jobs 4]
  tests/escape.py FILE --show
"""
import argparse, json, math, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

p = argparse.ArgumentParser()
p.add_argument("file")
p.add_argument("--seeds", type=int, default=36)
p.add_argument("--levels", default="012")
p.add_argument("--who", default="watch,sprint,walk,careful")
p.add_argument("--jobs", type=int, default=4)
p.add_argument("--show", action="store_true")
a = p.parse_args()


def one(job):
    level, who, first, n = job
    r = subprocess.run(["godot", "--headless", "--fixed-fps", "60", "--path", ".", "res://tests/escape.tscn", "--", level, str(first), str(n), who], capture_output=True, text=True)
    text = r.stdout + r.stderr
    if "SCRIPT ERROR" in text:
        print(text[text.index("SCRIPT ERROR"):][:600], file=sys.stderr)
    return [l[4:] for l in r.stdout.splitlines() if l.startswith("RUN ")]


if not a.show:
    lot = 6
    jobs = [(l, w, s, min(lot, a.seeds - s)) for w in a.who.split(",") for l in a.levels for s in range(0, a.seeds, lot)]
    with ThreadPoolExecutor(a.jobs) as pool, open(a.file, "w") as f:
        for lines in pool.map(one, jobs):
            f.writelines(l + "\n" for l in lines)

rows = [json.loads(l) for l in open(a.file)]
for who in ("watch", "sprint", "walk", "careful"):
    for level in range(3):
        rs = [r for r in rows if r["who"] == who and r["level"] == level]
        if not rs:
            continue
        name = "%-8s%-7s %3d runs" % (who, ("easy", "medium", "hard")[level], len(rs))
        n = len(rs)
        secs = sum(r["secs"] for r in rs)
        if who == "watch":
            d = sorted(x for r in rs for x in r["dist"])
            q = [d[int(len(d) * k)] for k in (0.1, 0.25, 0.5, 0.75, 0.9)]
            print(name, "within 10 m of the exit %.1f%% (16 m of corridor: %.1f%%); metres of corridor to it %s (10/25/50/75/90%%); within 44 m %.0f%%; rooms a minute %.1f" % (
                100 * sum(r["near"] for r in rs) / secs, 100 * sum(r["mouth"] for r in rs) / secs, "/".join("%.0f" % x for x in q),
                100 * sum(x <= 44 for x in d) / len(d), sum(r["rooms"] for r in rs) / secs * 60))
        else:
            out = sum(r["out"] for r in rs)
            k = out / n
            z = 1.64
            mid, half = (k + z * z / 2 / n) / (1 + z * z / n), z * math.sqrt(k * (1 - k) / n + z * z / 4 / n / n) / (1 + z * z / n)
            took = sorted(r["clock"] for r in rs if r["out"]) or [0]
            print(name, "out %3.0f%% (%.0f-%.0f), caught %d, neither %d; %.0f s (median); chases %.1f and noises followed %.1f a run" % (
                100 * k, 100 * (mid - half), 100 * (mid + half), sum(r["caught"] for r in rs), n - out - sum(r["caught"] for r in rs), took[len(took) // 2],
                sum(r["chases"] for r in rs) / n, sum(r["hunts"] for r in rs) / n))
