# Chapter 34, exercise 2 — inputs and configuration (milestone M2)

Method: `python3 pe.py imports` gives the candidate inputs (ini, data file, environment, registry); `strings`-style output from `../../tools/ghidra.sh out/stockroom.exe strings` gives the names
(`.\stockroom.ini`, `store`, `name`, `datafile`, `plugin`, `audit`, `limits`, `low`, `STOCKROOM_LOG`, `Software\Stockroom`, `Currency`); each name is then tested by changing it and running under Wine
(`out/lab` is a scratch copy; `check_ch34.py` does the same in a temporary directory).

- Ini (current directory): `[store] name`, `datafile` (`items.csv`), `plugin` (`report_text.dll`), `audit` (0); `[limits] low` (5). Claim C9: `low` is a strict "less than" (120 is not low at limit 120).
- Data file: `sku,qty,price_in_cents`, `#` comments; bad lines skipped and counted on standard error; 64 rows at most. Claim C12.
- Environment: `STOCKROOM_LOG` = a file name; appends `cmd=list rows=7` + CR LF per run. Claim C11.
- Registry: `HKCU\Software\Stockroom\Currency` (string) replaces the `$` prefix; tested in Wine's registry with `wine reg add` and removed again. Claim C11. On real Windows the key lives in the real registry: not run.
