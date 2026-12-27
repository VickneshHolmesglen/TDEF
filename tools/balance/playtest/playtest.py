"""Run the Sanctuary Defenders combat matrix or regenerate its reports."""
import argparse
import csv
import json
import statistics
import time
from collections import defaultdict
from pathlib import Path

from dashboard import render
from engine import ROOT, executable, simulate
from matrix import campaign, strategies, matrix

DEFAULT_OUT = ROOT / "reports/playtest"


def validate(row):
    waves = row["waves"]
    if row["outcome"] not in ("MISSION_COMPLETE", "DEFEAT"):
        raise ValueError("Incomplete simulation")
    if not waves or len(waves) > row["expected"] or (
            row["outcome"] == "MISSION_COMPLETE" and len(waves) != row["expected"]):
        raise ValueError("Missing wave data")
    if row["earned"] - row["spent"] != row["balance"] or min(
            row["earned"], row["spent"], row["balance"]) < 0:
        raise ValueError("Gold ledger mismatch")
    for i, w in enumerate(waves, 1):
        if (w["wave"] != i or w["spawn"] <= 0 or w["steps"] <= 0
                or min(w["leaks"], w["boss_leaks"], w["kills"]) < 0
                or w["boss_leaks"] > w["leaks"] or w["leaks"] + w["kills"] > w["spawn"]):
            raise ValueError(f"Invalid enemy accounting on wave {i}")
        for field, count in (("composition", "spawn"), ("escaped", "leaks")):
            if field in w and sum(w[field].values()) != w[count]:
                raise ValueError(f"Invalid {field} on wave {i}")


def check_matrix(rows):
    if not rows:
        raise ValueError("No results")
    seen, maps = set(), {}
    for row in rows:
        key = (row["mission"], row["seed"], row["strategy"])
        try:
            validate(row)
        except ValueError as err:
            raise ValueError(f"{key}: {err}") from err
        if key in seen or maps.setdefault(key[:2], row["map"]) != row["map"]:
            raise ValueError(f"Duplicate run or mismatched map {key}")
        seen.add(key)


def pairs(treatment, control):
    def key(row):
        return row["mission"], row["seed"], row["map"]
    index = {key(row): row for row in control}
    return [(row, index[key(row)]) for row in treatment if key(row) in index]


def total(row, field):
    return sum(w[field] for w in row["waves"])


def clean(row):
    return (row["outcome"] == "MISSION_COMPLETE" and not total(row, "leaks")
            and not total(row, "forced"))


def pct(n, d):
    return round(100 * n / d, 2) if d else None


def summarize(rows):
    n = len(rows)
    waves = [w for row in rows for w in row["waves"]]
    wins = sum(row["outcome"] == "MISSION_COMPLETE" for row in rows)
    perfect = sum(map(clean, rows))
    counts = {key: sum(w[key] for w in waves)
              for key in ("spawn", "kills", "leaks", "boss_leaks", "forced", "hero_damage")}
    mean = {f"avg_{key}": round(statistics.mean(r[key] for r in rows), 2)
            for key in ("earned", "spent", "balance")}
    return dict(runs=n, waves=len(waves), wins=wins, defeats=n-wins, clean=perfect,
                win_pct=pct(wins, n), clean_pct=pct(perfect, n),
                leak_pct=pct(counts["leaks"], counts["spawn"]),
                leaks_per_run=round(counts["leaks"] / n, 2), **counts,
                other_removals=counts["spawn"]-counts["kills"]-counts["leaks"],
                casts=sum(sum(w["casts"].values()) for w in waves), **mean)


def group(rows, field):
    result = defaultdict(list)
    for row in rows:
        result[row[field]].append(row)
    return result


def compare(rows):
    # Use two controls for alternating offense. A mix beating just the weaker
    # solo policy does not establish an advantage over the stronger one.
    groups = group(rows, "strategy")
    for name, treatments in groups.items():
        sample = treatments[0]
        build = sample["build"]
        controls = ["hero_only"] if sample["skill"] else list(dict.fromkeys(build)) if len(build) > 1 else []
        for control in controls:
            matched = pairs(treatments, groups.get(control, []))
            if not matched:
                continue
            # Death cuts exposure short. It must not earn credit for fewer leaks.
            completed = [(a, b) for a, b in matched
                         if a["outcome"] == b["outcome"] == "MISSION_COMPLETE"]
            changes = [total(b, "leaks") - total(a, "leaks") for a, b in completed]
            yield dict(strategy=name, control=control, pairs=len(matched),
                       both_won=len(completed),
                       avg_leaks_prevented=round(statistics.mean(changes), 2) if changes else None,
                       fewer=sum(v > 0 for v in changes), more=sum(v < 0 for v in changes),
                       tied=changes.count(0),
                       net_clean=sum(int(clean(a))-int(clean(b)) for a, b in matched),
                       net_wins=sum(int(a["outcome"] == "MISSION_COMPLETE") -
                                    int(b["outcome"] == "MISSION_COMPLETE") for a, b in matched),
                       avg_damage_prevented=round(statistics.mean(
                           total(b, "hero_damage")-total(a, "hero_damage") for a, b in completed), 2)
                       if completed else None)


def wave_stats(rows):
    for mission, runs in group(rows, "mission").items():
        for number in range(1, max(len(r["waves"]) for r in runs)+1):
            reached = [r["waves"] for r in runs if len(r["waves"]) >= number]
            current = [w[number-1] for w in reached]
            previous = [w[number-2] for w in reached] if number > 1 else []

            def rate(waves):
                return pct(sum(w["leaks"] for w in waves), sum(w["spawn"] for w in waves))

            yield dict(mission=mission, wave=number, runs=len(current), leak_pct=rate(current),
                       delta_pp=round(rate(current)-rate(previous), 2) if previous else None,
                       boss_leaks=sum(w["boss_leaks"] for w in current),
                       defeats=sum(r["outcome"] == "DEFEAT" and len(r["waves"]) == number for r in runs),
                       avg_damage=round(statistics.mean(w["hero_damage"] for w in current), 2),
                       peak=max(w["peak"] for w in current),
                       median_p95_us=statistics.median(w["p95_us"] for w in current),
                       max_us=max(w["max_us"] for w in current))


def enemies(rows):
    counts = defaultdict(lambda: [0, 0])
    for row in rows:
        for wave in row["waves"]:
            for monster, n in wave["composition"].items():
                counts[monster][0] += n
                counts[monster][1] += wave["escaped"].get(monster, 0)
    for monster, (spawn, leaks) in sorted(counts.items()):
        yield dict(enemy=monster, spawn=spawn, leaks=leaks, leak_pct=pct(leaks, spawn))


def coverage(rows):
    """Keep missing scenarios distinct from failed defenses in partial replays."""
    missions = list(group(rows, "mission"))
    for name, trials in group(rows, "strategy").items():
        by_mission = group(trials, "mission")
        result = {"strategy": name}
        for mission in missions:
            cases = by_mission.get(mission, [])
            result[mission] = pct(sum(map(clean, cases)), len(cases))
        yield result


def trial_stats(rows):
    for row in rows:
        yield dict(mission=row["mission"], seed=int(row["seed"]), strategy=row["strategy"],
                   map_hash=row["map"], outcome=row["outcome"], clean=clean(row),
                   waves=len(row["waves"]), expected=row["expected"], hero_hp=row["hero_hp"],
                   earned=row["earned"], spent=row["spent"], balance=row["balance"],
                   towers=sum(row["purchases"].values()),
                   casts=sum(sum(w["casts"].values()) for w in row["waves"]),
                   **{field: total(row, field) for field in ("spawn", "kills", "leaks", "boss_leaks", "forced")})


def reports(rows, out):
    check_matrix(rows)
    out.mkdir(parents=True, exist_ok=True)
    defenses = [r for r in rows if r["build"]]
    population = defenses or rows
    tables = {
        "missions": [dict(mission=k, **summarize(v)) for k, v in group(population, "mission").items()],
        "coverage": list(coverage(population)),
        "strategies": [dict(strategy=k, **summarize(v)) for k, v in group(rows, "strategy").items()],
        "comparisons": list(compare(rows)),
        "waves": list(wave_stats(population)),
        "enemies": list(enemies(population)),
    }
    for name, data in {**tables, "trials": list(trial_stats(rows))}.items():
        with (out / f"{name}.csv").open("w", newline="", encoding="utf8") as f:
            writer = csv.DictWriter(f, fieldnames=list(data[0]) if data else ["strategy", "control", "pairs"])
            writer.writeheader()
            writer.writerows(data)
    summary = summarize(population)
    (out / "index.html").write_text(render(tables, summary, rows, bool(defenses)), encoding="utf8")
    print(f'{len(rows)} runs, {sum(len(r["waves"]) for r in rows)} waves. '
          f'{"Tower policies" if defenses else "All policies"}: {summary["wins"]}/{summary["runs"]} wins, '
          f'{summary["clean"]} breach-free, {summary["forced"]} watchdog clears.')
    print(out / "index.html")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="Godot 4.6.2 executable. Defaults to GODOT or PATH.")
    parser.add_argument("--full", action="store_true", help="All missions, policies and two map seeds")
    parser.add_argument("--missions", nargs="+", choices=campaign())
    parser.add_argument("--strategies", nargs="+", choices=list(strategies()))
    parser.add_argument("--seeds", nargs="+", type=int)
    parser.add_argument("--workers", type=int, default=1)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--analyze", type=Path, metavar="JSONL", help="Report existing data without running Godot")
    args = parser.parse_args()
    if args.analyze:
        rows = [json.loads(line) for line in args.analyze.read_text(encoding="utf8").splitlines()]
    else:
        missions = args.missions or (campaign() if args.full else campaign()[:1])
        names = args.strategies or (list(strategies()) if args.full else ["hero_only", "archer", "skill_rng_volley"])
        seeds = args.seeds or ([2026, 7319] if args.full else [2026])
        jobs = matrix(missions, names, seeds)
        if not 1 <= args.workers <= 16:
            parser.error("--workers must be between 1 and 16")
        start = time.monotonic()
        rows = simulate(executable(args.godot), jobs, min(len(jobs), args.workers))
        check_matrix(rows)
        args.out.mkdir(parents=True, exist_ok=True)
        with (args.out / "runs.jsonl").open("w", encoding="utf8") as f:
            for row in rows:
                f.write(json.dumps(row, separators=(",", ":")) + "\n")
        print(f"Elapsed {time.monotonic()-start:.1f}s")
    reports(rows, args.out)


if __name__ == "__main__":
    main()
