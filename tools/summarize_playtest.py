"""Summarize ECHO's opt-in local playtest logs using only the standard library."""

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
import statistics
import sys


def summarize(path):
    builds = {}
    battles = {}
    last_checkpoint = {}
    node_entered_ms = {}
    elapsed_by_layer = defaultdict(list)
    economy = defaultdict(Counter)
    knockouts = Counter()
    triggers = Counter()
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        try:
            row = json.loads(line)
            if not isinstance(row, dict) or row.get("schema") != 1:
                raise ValueError("unsupported playtest schema")
            kind = row["kind"]
            if kind == "session":
                builds = {key: row[key] for key in ("build", "graph_version", "content_version")}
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
    return {
        "file": path.name, "version": builds, "battles": list(battles.values()),
        "runs": list(last_checkpoint.values()), "knockouts": knockouts,
        "collectible_triggers": triggers, "observed_resource_changes": economy,
        "observed_time_at_layer_ms": {
            key: {"samples": len(values), "median": statistics.median(values)}
            for key, values in elapsed_by_layer.items()
        },
    }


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
