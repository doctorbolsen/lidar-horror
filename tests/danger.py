#!/usr/bin/env python3
"""Runs tests/danger.gd on many seeds and adds it up. Not part of run.sh.

  tests/danger.py run FILE [--seeds 24] [--levels 012] [--jobs 5] [--rain]
  tests/danger.py show FILE [FILE...]      (rates, with 90% ranges from resampling whole runs)
"""
import argparse, collections, json, random, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

LEVELS = ("easy", "medium", "hard")


def run(a):
    jobs = [(int(l), s) for s in range(1, a.seeds + 1, 2) for l in a.levels]

    def one(job):
        cmd = ["godot", "--headless", "--fixed-fps", "60", "--path", ".", "res://tests/danger.tscn", "--", str(job[0]), str(job[1]), "2"]
        out = subprocess.run(cmd + (["rain"] if a.rain else []), capture_output=True, text=True)
        text = out.stdout + out.stderr
        if "SCRIPT ERROR" in text:
            print(text[text.index("SCRIPT ERROR"):][:600], file=sys.stderr)
        return [l[4:] for l in out.stdout.splitlines() if l.startswith("RUN ")]

    with ThreadPoolExecutor(a.jobs) as pool, open(a.file[0], "w") as f:
        for lines in pool.map(one, jobs):
            f.writelines(l + "\n" for l in lines)
            f.flush()


def rate(rows, key, per):
    secs = sum(r["secs"] for r in rows)
    return sum(r[key] for r in rows) / secs * per if secs else float("nan")


def spread(runs, f):
    """The value over all runs, and the range 90% of resamplings fall in."""
    dice = random.Random(1)
    got = sorted(f([r for run in dice.choices(runs, k=len(runs)) for r in run]) for _ in range(600))
    return "%5.1f (%4.1f-%4.1f)" % (f([r for run in runs for r in run]), got[30], got[569])


def show(a):
    for file in a.file:
        by = collections.defaultdict(list)
        for l in open(file):
            r = json.loads(l)
            by[r["level"], r["seed"]].append(r)
        print("\n" + file)
        for lv in range(3):
            runs = [v for (l, _), v in sorted(by.items()) if l == lv]
            if not runs:
                continue
            clean = sum(all(r["caught"] == 0 for r in run) for run in runs)
            mins = sorted(run[-1]["clock"] / 60 for run in runs)
            met = sorted(max(r["first"] for r in run) if max(r["first"] for r in run) > 0 else 9999 for run in runs)
            caught = sorted(sum(r["caught"] for r in run) for run in runs)
            print("%s: %d runs, never caught %d (%d%%), catches per run median %d, quartiles %d-%d; run %.0f min (%.0f-%.0f); first within 10 m after %.0f s (%.0f-%.0f); unfinished %d" % (
                LEVELS[lv], len(runs), clean, 100 * clean / len(runs), caught[len(runs) // 2], caught[len(runs) // 4], caught[3 * len(runs) // 4],
                mins[len(runs) // 2], mins[len(runs) // 4], mins[3 * len(runs) // 4], met[len(runs) // 2], met[len(runs) // 4], met[3 * len(runs) // 4],
                sum(run[-1]["unfinished"] for run in runs)))
            every = [[r for r in run] for run in runs]
            long = sorted(run[-1].get("quiet", 0) for run in runs)
            share = lambda key: spread(every, lambda rs: 100 * sum(r.get(key, 0) for r in rs) / max(1, sum(r["caught"] for r in rs)))
            print("  of %d catches, unheard %% %s, sudden %% %s; longest it stayed away %.0f s (%.0f-%.0f); breath held %.1f%% of the time" % (
                sum(caught), share("unheard"), share("sudden"), long[len(runs) // 2], long[len(runs) // 4], long[3 * len(runs) // 4],
                100 * sum(r.get("held", 0) for x in every for r in x) / sum(r["secs"] for x in every for r in x)))
            print("  lost   min  threat  %-18s%-18s%-18s%-18s%-18s%-18s%s" % ("<10 m %", "<20 m %", "path <10 %", "path <20 %", "chases/10 min", "catches/10 min", "hears/10 min"))
            for lost in list(range(5)) + ["all"]:
                part = [[r for r in run if lost in ("all", r["lost"])] for run in runs]
                part = [x for x in part if x]
                if not part:
                    continue
                rows = [r for x in part for r in x]
                print("  %-4s %5.0f   %.2f   %s" % (lost, sum(r["secs"] for r in rows) / 60, rate(rows, "threat", 1),
                    "  ".join(spread(part, lambda rs, k=k, n=n: rate(rs, k, n)) for k, n in (("near10", 100), ("near20", 100), ("path10", 100), ("path20", 100), ("chases", 600), ("caught", 600), ("heard", 600)))))


p = argparse.ArgumentParser()
p.add_argument("what", choices=["run", "show"])
p.add_argument("file", nargs="+")
p.add_argument("--seeds", type=int, default=24)
p.add_argument("--levels", default="012")
p.add_argument("--jobs", type=int, default=5)
p.add_argument("--rain", action="store_true")
a = p.parse_args()
run(a) if a.what == "run" else show(a)
