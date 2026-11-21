# Chapter 35, exercise 7 — exit codes and error behaviour (milestone M7)

| Situation | Message | Exit |
|---|---|---|
| success (`list`, `value`, `report`, `version`; `low` with nothing low; `audit`) | - | 0 |
| no argument | `usage: stockroom list|low|value|report|version` | 2 |
| unknown word (also `audit` when disabled) | `unknown command: WORD` | 2 |
| data file unreadable | `cannot read NAME` | 3 |
| plug-in cannot be loaded | `cannot load plugin NAME` | 4 |
| plug-in without `Render` | `plugin has no Render` | 4 |
| `low` printed at least one row | rows `LOW sku qty` | 5 |

Bad data lines are not errors: they go to standard error as `skipped N bad line(s)` and the run goes on. Claims C6, C8, C9, C10, C12. The table was produced by running each situation under Wine (`check_ch35.py`); `version` is handled before the ini file is read.
