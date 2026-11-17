# Notes for the lead (delete or keep)

- **Ignore lines:** none are needed. The repository's `.gitignore` is a whitelist (`**/*` then `!**/*.*`), so a
  file WITHOUT an extension is ignored: every stored file has one (the licence copies are `LICENSE.txt`,
  `LICENSE-MIT.txt`, `LICENSE.TXT`, `LICENSE-CC-BY-4.0.txt`). `fetch.sh` writes into the same paths as the stored
  files and never uses a `cache/` directory, so there is no scratch directory to ignore. If you want a safety
  line anyway: `reference/manuals/cache/`.
- **Size:** 73 stored files, 120.7 MB in total (`du` of the directory: 116 MB). Largest: `vendor/atmega328p-datasheet.pdf`
  34.3 MB, `vendor/intel-sdm.pdf` 26.7 MB (the combined volumes 1-4, under 50 MB, so no per-volume split),
  `vendor/uefi-2.11.pdf` 16.7 MB, `vendor/intel-optimization-v1.pdf` 14.8 MB, `riscv/riscv-spec.pdf` 8.9 MB.
  No file is near GitHub's 100 MB limit. Well under the 400 MB stop line.
- **Not stored:** the AMD64 APM (the amd.com document URLs we could try did not resolve from a script; nothing was
  guessed), Arm's Architecture Reference Manual (moving HTML target), wiki.osdev.org (HTTP 403 bot challenge),
  man pages. `MANIFEST.md` section C lists them with the reason.
- **Honest caveats:** the x86-64 psABI file is the older v1.0 PDF kept on the GitHub wiki, not the current master the
  books cite (the GitLab build artifact answers 403 to scripts). `riscv-isa` is a daily release drop
  (`riscv-isa-release-5f1104a-2026-11-17`), not a ratified-specification release. The LLVM, Microsoft, Rust and Arm
  items are source files (Markdown / reStructuredText), not rendered pages.
- **Checks run:** `sh reference/manuals/fetch.sh --check` verifies 73 of 73; `git add -n reference/manuals` lists all
  79 files (73 manuals + README.md, MANIFEST.md, MANIFEST.tsv, fetch.sh, gen_manifest.py, NOTES.md), none ignored;
  `tools/check_links.py` and `tools/check_prose.py` only scan chapters/appendices/`reference/*.md`, so they are
  unaffected and no chapter was edited.
- **make manuals:** not added (the Makefile is yours). A rule that works: `manuals:` then a tab and
  `@sh reference/manuals/fetch.sh`.
- **Not done:** no chapter was changed to link the local copies; the chapters still cite the vendor URLs.
