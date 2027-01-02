#!/usr/bin/env python3
"""Runs tests/crew.gd on many seeds and adds it up. Not part of run.sh.

  tests/crew.py run FILE [--seeds 12] [--levels 0123] [--people 14] [--jobs 4] [--loud]
  tests/crew.py show FILE [FILE...]
"""
import argparse, collections, json, statistics, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

LEVELS = ("OUTPOST", "STATION", "FACILITY", "COMPLEX")


def run(a):
    jobs = [(int(l), int(n), s) for s in range(1, a.seeds + 1, 2) for l in a.levels for n in a.people]

    def one(job):
        cmd = ["timeout", "500", "godot", "--headless", "--fixed-fps", "20", "--path", ".", "res://tests/crew.tscn", "--", *map(str, job), "2"] + (["loud"] if a.loud else [])
        out = subprocess.run(cmd, capture_output=True, text=True)
        text = out.stdout + out.stderr
        if "SCRIPT ERROR" in text:
            print(text[text.index("SCRIPT ERROR"):][:600], file=sys.stderr)
        return [l[4:] for l in out.stdout.splitlines() if l.startswith("RUN ")]

    with ThreadPoolExecutor(a.jobs) as pool, open(a.file[0], "w") as f:
        for lines in pool.map(one, jobs):
            f.writelines(l + "\n" for l in lines)
            f.flush()


def show(a):
    for file in a.file:
        by = collections.defaultdict(list)
        for l in open(file):
            r = json.loads(l)
            by[r["people"], r["level"]].append(r)
        print("\n" + file)
        print("people level     runs  won% |  min  | first meeting s | meetings/10min | chases/10min | catches/10min (per run) | fetches that cost another | brought back | m from body at 20 s, 40 s | in tunnels %, trips/10min")
        for (n, lv), rs in sorted(by.items()):
            t = sum(r["clock"] for r in rs) / 600
            won = sum(r["won"] and (n > 1 or r["caught"] == 0) for r in rs)
            med = lambda v: statistics.median(v) if v else float("nan")
            fetches = sum(r["fetches"] for r in rs)
            print("%d %-9s %5d  %3.0f%% | %5.1f | %5.0f | %5.1f | %5.1f | %5.1f (%.1f) | %s | %s | %4.0f %4.0f | %4.1f%% %4.1f" % (
                n, LEVELS[lv], len(rs), 100 * won / len(rs), med([r["clock"] for r in rs]) / 60, med([r["first"] if r["first"] > 0 else 9999 for r in rs]),
                sum(r["met"] for r in rs) / t, sum(r["chases"] for r in rs) / t, sum(r["caught"] for r in rs) / t, sum(r["caught"] for r in rs) / len(rs),
                "%2d/%2d" % (sum(r["fetch_cost"] for r in rs), fetches), "%2d" % sum(r["back"] for r in rs),
                med([d for r in rs for d in r["at20"]]), med([d for r in rs for d in r["at40"]]),
                100 * sum(r["under"] for r in rs) / (t * 600), sum(r["trips"] for r in rs) / t))


p = argparse.ArgumentParser()
p.add_argument("what", choices=("run", "show"))
p.add_argument("file", nargs="+")
p.add_argument("--seeds", type=int, default=12)
p.add_argument("--levels", default="0123")
p.add_argument("--people", default="14")
p.add_argument("--loud", action="store_true")
p.add_argument("--jobs", type=int, default=4)
a = p.parse_args()
if a.what == "run":
    run(a)
show(a)
