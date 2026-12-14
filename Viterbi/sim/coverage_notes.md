# Coverage closure notes

The regression collects raw `bcesft` coverage on all seven RTL files. It applies
no coverage exclusions and never forces DUT registers to manufacture hits.
`make coverage` accepts item 7.1.1 only when hits equal active points for every
applicable metric in every RTL design unit. A metric with zero active points is
N/A, not evidence of a tested condition or FSM.

The functional regression covers 16 plan items. On the supplied RTL, 18 raw
coverage points remain unreachable through legal input/reset sequences:

| RTL unit | Point | Reason |
|---|---|---|
| `viterbi_control` | Statement and branch for `default: control_state <= IDLE` | The two-bit FSM explicitly handles all four binary encodings. Reset establishes IDLE. This default requires X/Z or external register corruption. |
| `viterbi_control` | Both toggle directions on `path_metrics[3]` and `[4]` | PM00 starts at zero and never exceeds 5 in an eight-symbol frame. These bits remain zero. Four bins. |
| `viterbi_top` | Both toggle directions on `path_metrics[3]` and `[4]` | The same PM00 bound at the top-level connection. Four bins. |
| `viterbi_top` | Both toggle directions on `next_metrics[3]`, `[4]`, `[13]`, `[14]` | The PM00 and PM10 next metrics never exceed 5, including the combinational zero-symbol calculation during SELECT/WAIT/IDLE. Eight bins. |

The standalone ACS suite visits all 9,216 legal combinations and then checks a
return-to-zero vector to cover both directions of the outer-loop metric MSB.
Every other applicable code coverage point in the merged DU report is
covered. The controller's recognized FSM has four states and seven transitions.

`check_metric_bounds.py` independently enumerates all reachable metric vectors
after every possible received prefix at depths 1 through 8, covering 87,380
prefixes by exact state-set propagation. It also checks the next-metric values
after the shift register becomes zero. Run it with Python 3.10 or later:

```powershell
python check_metric_bounds.py
```

It writes `build/metric_bounds.json`. No simulator or spreadsheet package is
needed for this proof. The normal simulation flow requires only GNU Make and
QuestaSim with code coverage support.

The raw gate remains OPEN until the project's coverage scope accepts explicit
waivers for these points or the RTL/specification changes. The runner does not
silently exclude them, round a percentage up to 100%, or claim 17/17 PASS.
