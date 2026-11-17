# Evidence log: <sample name>

Sample: out/histo   sha256: <paste>   Tools: <names, versions>   Started: <date>

| ID  | Question           | What I ran       | Output in        | It shows    | Status   |
|-----|--------------------|------------------|------------------|-------------|----------|
| E01 | What kind of file? | `file out/histo` | evidence/e01.txt | ELF, PIE    | observed |
| E02 | Which libraries?   | `readelf -d`     | evidence/e02.txt | (a finding) | observed |
| E03 | Reads its env?     | strace, imports  | evidence/e03.txt | (a finding) | inferred |

Status: observed (a tool printed it), inferred (a conclusion; name the evidence), guess (untested).
Every claim in the report cites at least one ID. A guess is never reported as a fact.
