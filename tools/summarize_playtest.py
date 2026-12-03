"""Summarize ECHO's opt-in local playtest logs using only the standard library."""

import argparse
from collections import Counter, defaultdict
import json
import math
from pathlib import Path
import statistics
import sys


def performance_summary(values):
    if not values:
        return {}
    ordered = sorted(values)
    return {
        "samples": len(ordered), "median_ms": statistics.median(ordered) / 1000,
        "p95_ms": ordered[math.ceil(len(ordered) * 0.95) - 1] / 1000,
        "max_ms": ordered[-1] / 1000,
    }


def summarize(path):
    builds = {}
    battles = {}
    last_checkpoint = {}
    node_entered_ms = {}
    elapsed_by_layer = defaultdict(list)
    economy = defaultdict(Counter)
    knockouts = Counter()
    triggers = Counter()
    device = {}
    frame_times = defaultdict(list)
    scene_load_times = defaultdict(list)
    memory = defaultdict(list)
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        try:
            row = json.loads(line)
            if not isinstance(row, dict) or row.get("schema") != 1:
                raise ValueError("unsupported playtest schema")
            kind = row["kind"]
            if kind == "session":
                builds = {key: row[key] for key in ("build", "graph_version", "content_version")}
            elif kind == "performance_setup":
                device = {key: value for key, value in row.items() if key not in ("schema", "kind", "ms", "run")}
            elif kind in ("frame_batch", "scene_load"):
                key = row["scene"] + (":" + row["encounter"] if row["encounter"] else "")
                if kind == "frame_batch":
                    frame_times[key].extend(row["frame_us"])
                    if row["engine_static_bytes"] > 0:
                        memory[key].append(row["engine_static_bytes"])
                else:
                    scene_load_times[key].append(row["elapsed_us"])
            elif kind == "checkpoint":
                run = row["run"]
                previous = last_checkpoint.get(run)
                if previous is None or previous["region"] != row["region"]:
                    node_entered_ms[run] = row["ms"]
                if previous is not None and previous["region"] == row["region"]:
                    key = f'{row["region"]}:{previous["layer"]}'
                    if previous["node"] != row["node"] or (row["finish_reason"] and not previous["finish_reason"]):
                        if previous["layer"] >= 0:
                            elapsed_by_layer[key].append(max(0, row["ms"] - node_entered_ms[run]))
                        node_entered_ms[run] = row["ms"]
                    for resource in ("coins", "supplies"):
                        delta = row[resource] - previous[resource]
                        direction = "gained" if delta >= 0 else "spent"
                        economy[key][f"{resource}_{direction}"] += abs(delta)
                last_checkpoint[run] = row
            elif kind == "battle_opened":
                checkpoint = last_checkpoint.get(row["run"]) if row["spring"] else None
                battles[row["battle"]] = {
                    "encounter": row["encounter"], "party": row["party"],
                    "opened_ms": row["ms"], "restored": row["restored"], "ap_spent": 0,
                    "switches": 0, "automatic_switches": 0,
                    "region": checkpoint["region"] if checkpoint else "",
                    "layer": checkpoint["layer"] if checkpoint else None,
                }
            elif kind == "ap_spent":
                battles[row["battle"]]["ap_spent"] += row["amount"]
            elif kind == "settlement" and row["battle"] in battles:
                battles[row["battle"]]["shards"] = row["shards"]
            elif kind == "battle_event":
                battle = battles[row["battle"]]
                event = row["type"]
                if event == "party_switched":
                    key = "automatic_switches" if row.get("automatic") else "switches"
                    battle[key] += 1
                elif event == "member_downed":
                    key = f'{battle["region"]}:{battle["layer"]}:{row["target_id"]}'
                    knockouts[key] += 1
                elif event == "collectible_effect_resolved" and "collectible" in row:
                    triggers[row["collectible"]] += 1
                elif event in ("battle_victory", "battle_defeat"):
                    battle["result"] = event.removeprefix("battle_")
                    battle["duration_ms"] = row["ms"] - battle["opened_ms"]
        except (KeyError, TypeError, ValueError) as exc:
            raise ValueError(f"{path}:{line_number}: {exc}") from exc
    report = {
        "file": path.name, "version": builds, "battles": list(battles.values()),
        "runs": list(last_checkpoint.values()), "knockouts": knockouts,
        "collectible_triggers": triggers, "observed_resource_changes": economy,
        "observed_time_at_layer_ms": {
            key: {"samples": len(values), "median": statistics.median(values)}
            for key, values in elapsed_by_layer.items()
        },
    }
    if device:
        report["performance"] = {
            "device": device, "duration_ms": row["ms"],
            "frame_time": {key: performance_summary(values) for key, values in frame_times.items()},
            "scene_load": {key: performance_summary(values) for key, values in scene_load_times.items()},
            "engine_static_memory_bytes": {
                key: {"start": values[0], "end": values[-1], "sampled_peak": max(values)}
                for key, values in memory.items()
            },
        }
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="+", type=Path)
    args = parser.parse_args()
    try:
        reports = [summarize(path) for path in args.logs]
    except (OSError, ValueError) as exc:
        print(exc, file=sys.stderr)
        return 2
    print(json.dumps(reports, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
