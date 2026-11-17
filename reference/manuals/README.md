# Cached manuals and references

The three books cite official documents (Intel and AMD manuals, ABI and file-format specifications, RFCs, the
GNU and LLVM manuals, Microsoft's documentation). This directory keeps copies of the ones that could be fetched
from the vendor or standards body, so a reader can open the exact document the text was written against.

- `MANIFEST.md`: every file, its source URL, sha256, which chapters cite it, and its licence status in one line.
- `MANIFEST.tsv`: the same list for scripts. Both are produced by `gen_manifest.py`; do not edit them by hand.
- `fetch.sh`: verifies every stored file against the manifest and downloads any that is missing
  (`fetch.sh --check` verifies only; `--force` replaces files whose checksum differs).

## Two kinds of files

| Where | What | Licence status |
|---|---|---|
| `gnu/ nasm/ rfc/ riscv/ arm/ microsoft/ llvm/ ghidra/ rust/ misc/` | documents whose licence we read and which permits redistribution | **permissive licence** (GFDL-1.3, BSD-2-Clause, IETF Trust TLP-5, CC-BY-4.0, CC-BY-SA-4.0, Apache-2.0, MIT, CC0). The evidence is quoted per file in `MANIFEST.md`. |
| `vendor/` | Intel SDM and optimization manual, Microchip datasheets, UEFI, ELF and System V psABI, Ralf Brown's interrupt pages, two arXiv papers, one journal article, Linux syscall tables | **free download from the vendor; redistribution not explicitly granted** (committed on the repository owner's decision). |

Licence files that the permissive licences require are stored next to their documents (`LICENSE-*`,
`LICENSE.TXT`). Files are stored verbatim: nothing is edited, so the GNU manuals keep their Invariant Sections and
cover texts. Some are Markdown or reStructuredText sources (Microsoft Learn, LLVM, Rust, Arm), not the rendered pages.

## Preservation copies

The cached documents are preservation copies. They exist so that the references stay readable when a vendor
moves or removes a link, which happens often. Copyright stays with the owners of each document. If a rights
holder asks for a document to be removed, the repository owner will remove it; open an issue on the repository's
issue tracker to ask. Always prefer the original vendor URL (given in `MANIFEST.md`) for the current version: a
cached copy is a snapshot taken on the date of the commit.

## Citing a cached file from a chapter

Cite the official source first (the vendor URL, as the chapters do today). If you also want to point at the local
copy, use a relative link from the chapter's README, for example, from `chapters/24-linking/README.md`:

```text
[the ELF specification](../../reference/manuals/vendor/elf-tis-1.2.pdf)
```

and from `book_002/chapters/14-elf-internals/README.md` use `../../../reference/manuals/vendor/elf-tis-1.2.pdf`.
`tools/check_links.py` checks local links like any other, so a moved or missing file is caught.

## What is not cached

`MANIFEST.md`, section C, lists the cited references that are deliberately not stored (man pages that ship with
Ubuntu, rendered HTML documentation that changes with each release, books, and anything that could not be fetched
without guessing) and why.

## Adding or updating an entry

Add one `add(...)` / `vendor(...)` call to `gen_manifest.py` with the vendor URL and the licence evidence (read the
licence page; quote it), then run `python3 -I reference/manuals/gen_manifest.py`. It downloads what is missing,
computes the checksum and rewrites the manifest. A file over 100 MB cannot be pushed to GitHub: use the vendor's
per-volume files instead. Do not use a mirror of doubtful origin.
