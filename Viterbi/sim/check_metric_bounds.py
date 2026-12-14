"""Prove metric bounds over every legal received prefix of an eight-symbol frame."""
import json
from pathlib import Path

INFINITY = 31
INITIAL = (0, 31, 31, 31)

def advance(metrics, symbol):
    # Enumerate encoder transitions; do not reuse the RTL ACS wiring.
    result = [INFINITY] * 4
    for predecessor in range(4):
        newest, older = predecessor >> 1, predecessor & 1
        for bit in range(2):
            destination = 2 * bit + newest
            branch = ((bit ^ newest ^ older) << 1) | (bit ^ older)
            cost = min(INFINITY, metrics[predecessor] + (branch ^ symbol).bit_count())
            result[destination] = min(result[destination], cost)
    return tuple(result)

def main():
    reachable = {INITIAL}
    stage_reports = []
    register_pm00_max = 0
    next_pm00_max = 0
    next_pm10_max = 0
    for stage in range(1, 9):
        reachable = {advance(metrics, symbol) for metrics in reachable for symbol in range(4)}
        maxima = [max(metrics[state] for metrics in reachable) for state in range(4)]
        stage_reports.append({"symbols": stage, "distinct_metric_vectors": len(reachable), "maximum_by_state": maxima})
        register_pm00_max = max(register_pm00_max, maxima[0])
        next_pm00_max = max(next_pm00_max, maxima[0])
        next_pm10_max = max(next_pm10_max, maxima[2])
    # After symbol 8, encoded_shift is zero throughout SELECT/WAIT/IDLE.
    idle_next = {advance(metrics, 0) for metrics in reachable}
    next_pm00_max = max(next_pm00_max, max(metrics[0] for metrics in idle_next))
    next_pm10_max = max(next_pm10_max, max(metrics[2] for metrics in idle_next))
    assert register_pm00_max < 8 and next_pm00_max < 8 and next_pm10_max < 8
    report = {
        "initial_metrics": INITIAL,
        "all_received_prefixes_covered": sum(4 ** t for t in range(1, 9)),
        "stages": stage_reports,
        "register_pm00_max": register_pm00_max,
        "next_pm00_max_including_idle": next_pm00_max,
        "next_pm10_max_including_idle": next_pm10_max,
        "unreachable_register_bits": ["path_metrics[3]", "path_metrics[4]"],
        "unreachable_next_bits": ["next_metrics[3]", "next_metrics[4]", "next_metrics[13]", "next_metrics[14]"],
        "controller_default": "All four encodings of the two-bit FSM are explicit case arms; reset initializes IDLE. The default requires X/Z or external state corruption.",
    }
    output = Path(__file__).resolve().parent / "build" / "metric_bounds.json"
    output.parent.mkdir(exist_ok=True)
    output.write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report, indent=2))

if __name__ == "__main__":
    main()
