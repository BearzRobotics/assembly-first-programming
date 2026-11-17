# Implementation record: tabfmt_v1.py (first implementation)

## 1. What this record is about
- `spec/tabfmt-spec-v1.md`  sha256 `2746f2d266af5bbc735b665d98b95113f7fbb3956926581373a3f6d28c28298b`
- `impl/tabfmt_v1.py`  sha256 `845f8edc7d1187dce75a0321c71f4d86bbbae7e56b325d065b455dba5e478a18`

## 2. Where the information came from
- Specification version 1: the lab presents it as the result of a first round of black-box experiments with the original (small files).
- The original was not consulted while implementing; its source and disassembly were not read. The implementation was written from the nine rules of the specification only.
- Roles: in the lab one author played the analyst, the implementer and the tester, so these statements describe the procedure, not independent evidence.

## 3. Test results at this version
- `python3 conform.py impl/tabfmt_v1.py`: 55 cases, 20 failed
- `python3 difftest.py --seed 1 --count 500 --impl impl/tabfmt_v1.py`: unexplained differences: 176
- `python3 fuzz.py --impl impl/tabfmt_v1.py`: impl crashes: 171 (154 UnicodeDecodeError, 17 ValueError); the original: 0

## 4. Deviations from the original
- none decided; every difference found is a defect of this version or of specification version 1.

## 5. Known limits
- Fails 20 of the 55 cases; do not use as a replacement.
- Crashes with a traceback on input that is not UTF-8 and on `-w` values that are not integers.
- Options are read word by word (no bundling, no `--`, no options after FILE); directories, carriage returns, NUL bytes and the 4095-byte limit are not handled as the original does.
- The generator covers tables of at most 4 columns and 8 rows.
