#!/usr/bin/env python3 -I
"""Maintainer tool: (re)build reference/manuals/MANIFEST.tsv and MANIFEST.md.

Every cited manual is one entry in ENTRIES below, with the licence and the evidence for it.
  mode "commit": permissive licence (evidence quoted): stored in the repository under reference/manuals/<dest>.
  mode "owner" : free vendor download, redistribution not explicitly granted: stored on the repository owner's decision.
fetch.sh verifies every stored file against MANIFEST.tsv and re-downloads any that is missing.
Run (needs network for entries whose file is missing):   python3 -I reference/manuals/gen_manifest.py
It downloads what is missing, computes size and sha256, and writes the two manifest files.
Readers do not need this script: they use fetch.sh (see README.md).
"""
import hashlib, os, shutil, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
GH = "https://raw.githubusercontent.com/"
GHIDRA = "/stuff/tools/ghidra_12.2_PUBLIC"

CC_BY = "https://creativecommons.org/licenses/by/4.0/"
GFDL = "GNU Free Documentation License 1.3 (stated on the manual's title pages)"

# (id, title, mode, dest, url, licence, evidence, cited_by)
E = []
def add(id, title, mode, dest, url, licence, evidence, cited, local=None):
    E.append(dict(id=id, title=title, mode=mode, dest=dest, url=url, licence=licence,
                  evidence=evidence, cited=cited, local=local))

# ---------------------------------------------------------------- committed: GNU manuals
for name, url, cited in [
    ("as", "https://sourceware.org/binutils/docs/as.pdf", "Book 1 (assembler directives, Chapters 2-8)"),
    ("ld", "https://sourceware.org/binutils/docs/ld.pdf", "Book 1 Chapters 24-26, Book 2 Chapter 16"),
    ("binutils", "https://sourceware.org/binutils/docs/binutils.pdf", "Books 1-2 (objdump, readelf, nm, strip)"),
    ("gdb", "https://sourceware.org/gdb/current/onlinedocs/gdb.pdf", "Book 1 Chapter 22, Book 2 Chapters 8-12"),
    ("gcc", "https://gcc.gnu.org/onlinedocs/gcc.pdf", "Books 1-2 (code-generation options)"),
    ("make", "https://www.gnu.org/software/make/manual/make.pdf", "all books (Makefiles)")]:
    add("gnu-" + name, "GNU " + name + " manual (PDF, current release)", "commit", f"gnu/{name}.pdf", url,
        "GFDL-1.3",
        "The PDF's own copyright page: 'Permission is granted to copy, distribute and/or modify this document "
        "under the terms of the GNU Free Documentation License, Version 1.3 or any later version'. "
        "Stored verbatim, which keeps the Invariant Sections and cover texts the gdb, gcc and make manuals carry.",
        cited)
add("nasm", "NASM manual 3.02 (PDF)", "commit", "nasm/nasmdoc.pdf", "https://www.nasm.us/xdoc/3.02/nasmdoc.pdf",
    "BSD-2-Clause",
    "Section 1.1.1 License of the PDF: 'NASM is under the so-called 2-clause BSD license' and the first page says "
    "'This document is redistributable under the license given in the section \"License\"'.",
    "Book 1 Appendix B (assembler comparison)")

# ---------------------------------------------------------------- committed: RFCs
for n, why in [(768, "UDP"), (1950, "zlib"), (1951, "deflate"), (1952, "gzip"), (3629, "UTF-8"),
               (9112, "HTTP/1.1"), (9293, "TCP")]:
    add(f"rfc{n}", f"RFC {n} ({why})", "commit", f"rfc/rfc{n}.txt", f"https://www.rfc-editor.org/rfc/rfc{n}.txt",
        "IETF Trust Legal Provisions 5 (TLP-5)",
        "https://trustee.ietf.org/documents/trust-legal-provisions/tlp-5/ : the Trust grants a worldwide right "
        "'to copy, publish, display and distribute IETF Contributions and IETF Documents in full and without "
        "modification'. Stored unmodified.",
        "Book 1 Chapter 8/10 (UTF-8), Book 2 Chapters 23-24")

# ---------------------------------------------------------------- committed: RISC-V (CC-BY-4.0)
RV = "The repository's LICENSE file is Creative Commons Attribution 4.0 International (GitHub reports CC-BY-4.0)."
add("riscv-isa", "RISC-V ISA manual, release riscv-isa-release-5f1104a-2026-11-17 (unprivileged + privileged, PDF)",
    "commit", "riscv/riscv-spec.pdf",
    "https://github.com/riscv/riscv-isa-manual/releases/download/riscv-isa-release-5f1104a-2026-11-17/riscv-spec.pdf",
    "CC-BY-4.0", RV + " https://github.com/riscv/riscv-isa-manual/blob/main/LICENSE", "Book 1 Chapter 30")
add("riscv-psabi", "RISC-V ELF psABI, calling convention (riscv-cc.adoc, master)", "commit", "riscv/riscv-cc.adoc",
    GH + "riscv-non-isa/riscv-elf-psabi-doc/master/riscv-cc.adoc", "CC-BY-4.0",
    RV + " https://github.com/riscv-non-isa/riscv-elf-psabi-doc/blob/master/LICENSE", "Book 1 Chapter 30")
add("riscv-psabi-pdf", "RISC-V ELF psABI v1.0 (riscv-abi.pdf, release)", "commit", "riscv/riscv-abi.pdf",
    "https://github.com/riscv-non-isa/riscv-elf-psabi-doc/releases/download/v1.0/riscv-abi.pdf", "CC-BY-4.0",
    RV, "Book 1 Chapter 30")
add("riscv-sbi", "RISC-V SBI specification v3.0 (PDF)", "commit", "riscv/riscv-sbi.pdf",
    "https://github.com/riscv-non-isa/riscv-sbi-doc/releases/download/v3.0/riscv-sbi.pdf", "CC-BY-4.0",
    RV + " https://github.com/riscv-non-isa/riscv-sbi-doc/blob/master/LICENSE", "Book 1 Chapter 30")
add("riscv-asm", "RISC-V assembly programmer's manual v0.0.1 (PDF)", "commit", "riscv/riscv-asm.pdf",
    "https://github.com/riscv-non-isa/riscv-asm-manual/releases/download/v0.0.1/riscv-asm.pdf", "CC-BY-4.0",
    RV + " https://github.com/riscv-non-isa/riscv-asm-manual/blob/master/LICENSE", "Book 1 Chapter 30")
add("riscv-license", "CC-BY-4.0 text (copy of the RISC-V repositories' LICENSE)", "commit", "riscv/LICENSE-CC-BY-4.0.txt",
    GH + "riscv-non-isa/riscv-elf-psabi-doc/master/LICENSE", "CC-BY-4.0", "The licence text itself.", "-")

# ---------------------------------------------------------------- committed: Arm
add("arm-aapcs64", "Arm AAPCS64 (aapcs64.rst, abi-aa main)", "commit", "arm/aapcs64.rst",
    GH + "ARM-software/abi-aa/main/aapcs64/aapcs64.rst", "CC-BY-SA-4.0 (+ patent licence grant)",
    "https://github.com/ARM-software/abi-aa/blob/main/LICENSE.md : 'The ABI documents are currently licensed under "
    "the Creative Commons Attribution-ShareAlike 4.0 International License + grant of Patent License'; "
    "aapcs64/LICENSE repeats it (copy below).",
    "Book 1 Chapter 31")
add("arm-aapcs64-license", "Licence file of the aapcs64 directory", "commit", "arm/LICENSE-aapcs64.txt",
    GH + "ARM-software/abi-aa/main/aapcs64/LICENSE", "CC-BY-SA-4.0", "The licence text itself.", "-")

# ---------------------------------------------------------------- committed: Microsoft (CC-BY-4.0 docs repos)
MS = "The repository's LICENSE is Creative Commons Attribution 4.0 International (code samples: LICENSE-CODE, MIT)."
def ms(id, repo, branch, path, dest, cited):
    add(id, f"Microsoft Learn source: {path} ({repo})", "commit", f"microsoft/{dest}",
        GH + f"MicrosoftDocs/{repo}/{branch}/{path}", "CC-BY-4.0",
        MS + f" https://github.com/MicrosoftDocs/{repo}/blob/{branch}/LICENSE. Markdown source, not the rendered page.",
        cited)
ms("ms-pe", "win32", "docs", "desktop-src/Debug/pe-format.md", "pe-format.md", "Book 2 Chapters 15, 18-22")
ms("ms-x64cc", "cpp-docs", "main", "docs/build/x64-calling-convention.md", "x64-calling-convention.md", "Book 1 Chapter 24/25, Book 2 Chapter 6")
ms("ms-x64sw", "cpp-docs", "main", "docs/build/x64-software-conventions.md", "x64-software-conventions.md", "Book 2 Chapter 6")
ms("ms-entry", "cpp-docs", "main", "docs/build/reference/entry-entry-point-symbol.md", "entry-entry-point-symbol.md", "Book 1 Chapter 24")
ms("ms-subsystem", "cpp-docs", "main", "docs/build/reference/subsystem-specify-subsystem.md", "subsystem-specify-subsystem.md", "Book 1 Chapter 24")
ms("ms-readfile", "sdk-api", "docs", "sdk-api-src/content/fileapi/nf-fileapi-readfile.md", "nf-fileapi-readfile.md", "Book 1 Chapter 24")
ms("ms-writefile", "sdk-api", "docs", "sdk-api-src/content/fileapi/nf-fileapi-writefile.md", "nf-fileapi-writefile.md", "Book 1 Chapter 24")
ms("ms-exitprocess", "sdk-api", "docs", "sdk-api-src/content/processthreadsapi/nf-processthreadsapi-exitprocess.md", "nf-processthreadsapi-exitprocess.md", "Book 1 Chapter 24")
ms("ms-getstdhandle", "console-docs", "main", "docs/getstdhandle.md", "getstdhandle.md", "Book 1 Chapter 24")
for f in ["install", "basic-commands", "compare-versions", "filesystems", "setup/environment", "troubleshooting"]:
    ms("ms-wsl-" + f.replace("/", "-"), "WSL", "main", f"WSL/{f}.md", "wsl-" + f.replace("/", "-") + ".md", "Appendix A (Linux/WSL setup)")
add("ms-license", "CC-BY-4.0 text (copy of the MicrosoftDocs repositories' LICENSE)", "commit", "microsoft/LICENSE-CC-BY-4.0.txt",
    GH + "MicrosoftDocs/WSL/main/LICENSE", "CC-BY-4.0", "The licence text itself.", "-")

# ---------------------------------------------------------------- committed: LLVM (Apache-2.0 WITH LLVM-exception)
LL = ("https://github.com/llvm/llvm-project/blob/main/LICENSE.TXT : 'The LLVM Project is under the Apache License "
      "v2.0 with LLVM Exceptions' (documentation lives in the same repository). Markdown sources, not the HTML.")
for id, path, cited in [
    ("llvm-codegen", "llvm/docs/CodeGenerator.md", "Book 1 Chapter 11"),
    ("llvm-mc", "llvm/docs/CommandGuide/llvm-mc.md", "Book 1 Chapter 2"),
    ("llvm-nm", "llvm/docs/CommandGuide/llvm-nm.md", "Book 1/2 (nm)"),
    ("llvm-objcopy", "llvm/docs/CommandGuide/llvm-objcopy.md", "Book 1 Chapters 27-30"),
    ("llvm-objdump", "llvm/docs/CommandGuide/llvm-objdump.md", "Books 1-2 (disassembly)"),
    ("llvm-riscv", "llvm/docs/RISCVUsage.md", "Book 1 Chapter 30"),
    ("clang-asan", "clang/docs/AddressSanitizer.md", "Book 1 Chapter 22"),
    ("lld-windows", "lld/docs/windows_support.md", "Book 1 Chapter 24, Book 2 Chapter 15"),
    ("lldb-map", "lldb/docs/use/map.md", "Book 1 Chapter 22 (gdb to lldb)"),
    ("lldb-tutorial", "lldb/docs/use/tutorial.md", "Book 1 Chapter 22")]:
    add(id, f"LLVM documentation source: {path}", "commit", "llvm/" + path.split("/docs/")[-1].replace("/", "_"),
        GH + "llvm/llvm-project/main/" + path, "Apache-2.0 WITH LLVM-exception", LL, cited)
add("llvm-license", "LLVM LICENSE.TXT", "commit", "llvm/LICENSE.TXT", GH + "llvm/llvm-project/main/LICENSE.TXT",
    "Apache-2.0 WITH LLVM-exception", "The licence text itself.", "-")

# ---------------------------------------------------------------- committed: Ghidra (Apache-2.0), Rust reference, splitmix64
add("ghidra-start", "Ghidra 12.2 GettingStarted.md (from the PUBLIC release)", "commit", "ghidra/GettingStarted.md",
    "https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.2_build/ghidra_12.2_PUBLIC_20261016.zip",
    "Apache-2.0", "The release's LICENSE file is the Apache License 2.0 (copied below). Copied from the unpacked release.",
    "Book 2 Chapters 5, 7, Appendix B", local=GHIDRA + "/GettingStarted.md")
add("ghidra-cheat", "Ghidra 12.2 CheatSheet.html (from the PUBLIC release)", "commit", "ghidra/CheatSheet.html",
    "https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.2_build/ghidra_12.2_PUBLIC_20261016.zip",
    "Apache-2.0", "As above.", "Book 2 Chapter 5 (GUI statements)", local=GHIDRA + "/docs/CheatSheet.html")
add("ghidra-license", "Ghidra LICENSE (Apache-2.0)", "commit", "ghidra/LICENSE.txt", "(release zip)", "Apache-2.0",
    "The licence text itself.", "-", local=GHIDRA + "/LICENSE")
RUST = ("https://github.com/rust-lang/reference : the repository carries LICENSE-MIT and LICENSE-APACHE "
        "(dual MIT OR Apache-2.0); stored as Markdown source.")
for p in ["abi", "type-layout", "items/external-blocks"]:
    add("rust-ref-" + p.replace("/", "-"), f"The Rust Reference: {p}.md", "commit",
        "rust/reference-" + p.replace("/", "-") + ".md", GH + f"rust-lang/reference/master/src/{p}.md",
        "MIT OR Apache-2.0", RUST, "Book 1 Chapters 15, 25 (Transfer sections)")
add("rust-license-mit", "Rust Reference LICENSE-MIT", "commit", "rust/LICENSE-MIT.txt",
    GH + "rust-lang/reference/master/LICENSE-MIT", "MIT", "The licence text itself.", "-")
add("splitmix64", "splitmix64.c (Sebastiano Vigna)", "commit", "misc/splitmix64.c",
    "https://prng.di.unimi.it/splitmix64.c", "CC0-1.0",
    "The file's own header: 'the author has dedicated all copyright and related and neighboring rights to this "
    "software to the public domain worldwide. Permission to use, copy, modify, and/or distribute this software for "
    "any purpose with or without fee is hereby granted.'", "Book 1 Chapter 12/17 (random)")

# ---------------------------------------------------------------- vendor documents (mode "owner")
# Free to download from the vendor; no licence found that grants redistribution (and none that forbids it).
# They are committed on the repository owner's decision as preservation copies (README.md, "Preservation copies").
NOGRANT = "Free to download from the vendor's site; redistribution not explicitly granted."
def vendor(id, title, dest, url, owner, cited="", extra=""):
    add(id, title, "owner", "vendor/" + dest, url, owner + ", redistribution not explicitly granted",
        NOGRANT + (" " + extra if extra else ""), cited)
vendor("intel-sdm", "Intel 64 and IA-32 Architectures Software Developer's Manual, combined volumes 1-4",
       "intel-sdm.pdf", "https://cdrdv2.intel.com/v1/dl/getContent/671200", "Intel copyright", "",
       "Landing page: https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html. The combined file is under 50 MB, so the per-volume files are not needed.")
vendor("intel-opt", "Intel 64 and IA-32 Architectures Optimization Reference Manual, Volume 1 (248966)",
       "intel-optimization-v1.pdf", "https://cdrdv2.intel.com/v1/dl/getContent/814198", "Intel copyright")
vendor("amd64-apm-all", "AMD64 Architecture Programmer's Manual, Volumes 1-5 combined (publication 40332)",
       "amd64-apm-volumes-1-5.pdf", "https://www.amd.com/en/support/tech-docs", "AMD copyright", "",
       "Downloaded by the repository owner from AMD's documentation site; amd.com refuses scripts, so fetch.sh cannot re-download it (place the file by hand).")
vendor("amd64-apm-v1", "AMD64 Architecture Programmer's Manual, Volume 1: Application Programming (24592)",
       "amd64-apm-volume-1.pdf", "https://www.amd.com/en/support/tech-docs", "AMD copyright", "",
       "Downloaded by the repository owner from AMD's documentation site; fetch.sh cannot re-download it.")
vendor("avr-datasheet", "Microchip ATmega48A/PA/88A/PA/168A/PA/328/P datasheet DS40002061A", "atmega328p-datasheet.pdf",
       "https://ww1.microchip.com/downloads/en/DeviceDoc/ATmega48A-PA-88A-PA-168A-PA-328-P-DS-DS40002061A.pdf", "Microchip copyright")
vendor("avr-iset", "Microchip AVR Instruction Set Manual DS40002198", "avr-instruction-set.pdf",
       "https://ww1.microchip.com/downloads/en/DeviceDoc/AVR-InstructionSet-Manual-DS40002198.pdf", "Microchip copyright")
vendor("uefi-spec", "UEFI Specification 2.11 (final)", "uefi-2.11.pdf",
       "https://uefi.org/sites/default/files/resources/UEFI_Spec_Final_2.11.pdf", "UEFI Forum copyright", "",
       "The link is the one on https://uefi.org/specifications.")
vendor("elf-spec", "Tool Interface Standard (TIS) Executable and Linking Format specification v1.2", "elf-tis-1.2.pdf",
       "https://refspecs.linuxfoundation.org/elf/elf.pdf", "TIS Committee / Intel copyright", "",
       "The PDF carries trademark notices and no licence grant.")
vendor("i386-psabi", "System V ABI, Intel386 architecture processor supplement 1.1 (hjl-tools wiki)", "intel386-psabi-1.1.pdf",
       "https://github.com/hjl-tools/x86-psABI/wiki/intel386-psABI-1.1.pdf", "Authors' copyright (no licence stated)", "",
       "The PDF and the wiki state no licence.")
vendor("x86-64-abi", "System V ABI, x86-64 psABI version 1.0 (hjl-tools wiki build)", "x86-64-psabi-1.0.pdf",
       "https://raw.githubusercontent.com/wiki/hjl-tools/x86-psABI/x86-64-psABI-1.0.pdf", "Authors' copyright (no licence stated)", "",
       "The books cite the GitLab repository https://gitlab.com/x86-psABI/x86-64-abi (its build artifact answers HTTP 403 to scripts), "
       "so this is the older v1.0 PDF the maintainers kept on the GitHub wiki, not the current master.")
add("linux-syscall64", "Linux x86-64 system call table (syscall_64.tbl, master)", "owner", "vendor/syscall_64.tbl",
    GH + "torvalds/linux/master/arch/x86/entry/syscalls/syscall_64.tbl", "GPL-2.0 WITH Linux-syscall-note (the file's own SPDX line)",
    "The file's first line is `SPDX-License-Identifier: GPL-2.0 WITH Linux-syscall-note` (Linux kernel tree, COPYING). Master snapshot; it changes with every release.", "")
add("linux-syscall32", "Linux x86 (32-bit) system call table (syscall_32.tbl, master)", "owner", "vendor/syscall_32.tbl",
    GH + "torvalds/linux/master/arch/x86/entry/syscalls/syscall_32.tbl", "GPL-2.0 WITH Linux-syscall-note (the file's own SPDX line)",
    "As syscall_64.tbl.", "")
vendor("arxiv-1402", "arXiv:1402.6246", "arxiv-1402.6246.pdf", "https://arxiv.org/pdf/1402.6246", "Authors' copyright (arXiv)")
vendor("arxiv-1805", "arXiv:1805.10941", "arxiv-1805.10941.pdf", "https://arxiv.org/pdf/1805.10941", "Authors' copyright (arXiv)")
vendor("jss-xorshift", "Marsaglia, Xorshift RNGs, Journal of Statistical Software 8(14)", "xorshift-marsaglia.pdf",
       "https://www.jstatsoft.org/index.php/jss/article/download/v008i14/916", "Journal of Statistical Software")
for n, p in [(10, "int-10"), (13, "int-13"), (16, "int-16")]:
    vendor(f"ctyme-{p}", f"Ralf Brown's Interrupt List, page {p} (ctyme.com)", f"ctyme-{p}.html",
           f"https://www.ctyme.com/intr/{p}.htm", "Ralf Brown (third-party hosting)")

# ---------------------------------------------------------------- added: Book 2/3 references (fetched 2026-11-17)
vendor("acpi-spec", "ACPI Specification, Release 6.6 (May 13, 2025)", "acpi-6.6.pdf",
       "https://uefi.org/sites/default/files/resources/ACPI_Spec_6.6.pdf", "UEFI Forum copyright", "Book 3 (boot, hardware)",
       "The link is the one on https://uefi.org/specifications.")
vendor("dwarf5", "DWARF Debugging Information Format, Version 5", "dwarf5.pdf", "https://dwarfstd.org/doc/DWARF5.pdf",
       "DWARF Debugging Information Format Committee copyright", "Books 2-3 (debug information)",
       "Linked from https://dwarfstd.org/dwarf5std.html.")
vendor("multiboot", "Multiboot specification (GNU GRUB manual, PDF)", "multiboot.pdf",
       "https://www.gnu.org/software/grub/manual/multiboot/multiboot.pdf", "Free Software Foundation (GNU documentation licence)",
       "Book 3 (boot)", "The books cite the HTML edition https://www.gnu.org/software/grub/manual/multiboot/multiboot.html; same text.")
vendor("man-pages", "Linux man-pages 6.20 (source tarball, kernel.org)", "man-pages-6.20.tar.xz",
       "https://www.kernel.org/pub/linux/docs/man-pages/man-pages-6.20.tar.xz", "Various free licences (see the tarball's COPYING / LICENSES), mixed per page",
       "Books 1-3 (man7.org links)", "Official release directory https://www.kernel.org/pub/linux/docs/man-pages/ ; the tarball ships its own licence texts.")
vendor("zig-langref", "Zig 0.17.1 language reference (HTML, as served)", "zig-0.17.1-langref.html",
       "https://ziglang.org/documentation/0.17.1/", "Zig Software Foundation (the Zig project is MIT-licensed)", "Book 3 (Zig chapters)",
       "Self-contained single page; stored verbatim.")
vendor("zig-std-sources", "Zig 0.17.1 standard library sources used by the std documentation (sources.tar)", "zig-0.17.1-std-sources.tar",
       "https://ziglang.org/documentation/0.17.1/std/sources.tar", "Zig Software Foundation (the Zig project is MIT-licensed)", "Book 3 (Zig chapters)",
       "The archive the official std docs page loads to render its pages.")

# ---------------------------------------------------------------- legal texts (Book 2 Chapter 31)
# Fetched 2026-11-17. Texts are stored verbatim as served (HTML/XML). The chapter says: not legal advice.
PD = ("govinfo's policies page (https://www.govinfo.gov/about/policies) says: 'The intent of the section is to place in the "
      "public domain all work of the United States Government' (17 U.S.C. 105).")
for id, title, dest, url, loc, cited in [
    ("us-17usc1201", "17 U.S.C. 1201, circumvention of copyright protection systems (US Code 2023 edition, govinfo)", "legal/us-17usc1201.htm",
     "https://www.govinfo.gov/content/pkg/USCODE-2023-title17/html/USCODE-2023-title17-chap12-sec1201.htm", "us-17usc1201.htm", "Book 2 Chapter 31"),
    ("us-17usc117", "17 U.S.C. 117, limitations on exclusive rights: computer programs (US Code 2023 edition, govinfo)", "legal/us-17usc117.htm",
     "https://www.govinfo.gov/content/pkg/USCODE-2023-title17/html/USCODE-2023-title17-chap1-sec117.htm", "us-17usc117.htm", "Book 2 Chapter 31"),
    ("us-18usc1030", "18 U.S.C. 1030, fraud and related activity in connection with computers (US Code 2023 edition, govinfo)", "legal/us-18usc1030.htm",
     "https://www.govinfo.gov/content/pkg/USCODE-2023-title18/html/USCODE-2023-title18-partI-chap47-sec1030.htm", "us-18usc1030.htm", "Book 2 Chapter 31"),
    ("us-37cfr201-40", "37 CFR 201.40, exemptions to prohibition against circumvention (CFR 2023 edition, govinfo XML)", "legal/us-37cfr201.40.xml",
     "https://www.govinfo.gov/content/pkg/CFR-2023-title37-vol1/xml/CFR-2023-title37-vol1-sec201-40.xml", "us-37cfr201.40.xml", "Book 2 Chapter 31"),
    ("doj-cfaa-2022", "US Department of Justice press release, new policy for charging cases under the CFAA, 19 May 2022", "legal/doj-cfaa-policy-2022.html",
     "https://www.justice.gov/archives/opa/pr/department-justice-announces-new-policy-charging-cases-under-computer-fraud-and-abuse-act", "doj-cfaa-policy-2022.html", "Book 2 Chapter 31")]:
    add(id, title, "commit", dest, url, "US Government work (public domain, 17 U.S.C. 105)", PD, cited, local="/stuff/tmp/claude/claude-1000/-stuff-git-assembly-first-programming/9213a270-bfc3-42e5-9db9-41b727bc0f79/scratchpad/legal/" + loc)
add("uk-cdpa-50b", "Copyright, Designs and Patents Act 1988, section 50B (decompilation), legislation.gov.uk", "commit", "legal/uk-cdpa-1988-s50B.html",
    "https://www.legislation.gov.uk/ukpga/1988/48/section/50B", "Open Government Licence v3.0",
    "https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/ : 'You are free to: copy, publish, distribute and transmit the Information'; "
    "the legislation.gov.uk page says its text is available under the Open Government Licence v3.0. The page warns that revised legislation 'may not be fully up to date'.",
    "Book 2 Chapter 31", local="/stuff/tmp/claude/claude-1000/-stuff-git-assembly-first-programming/9213a270-bfc3-42e5-9db9-41b727bc0f79/scratchpad/legal/uk50b.html")
add("eu-2009-24", "Directive 2009/24/EC on the legal protection of computer programs (Official Journal L 111, 5.5.2009), XHTML from the Publications Office", "owner",
    "legal/eu-directive-2009-24.xhtml", "https://publications.europa.eu/resource/celex/32009L0024",
    "EU legal text; reuse terms not verified for this exact file",
    "Fetched with the header 'Accept: application/xhtml+xml' from the Publications Office's CELLAR resolver (EUR-Lex itself answers scripts with a bot challenge, HTTP 202). "
    "The European Commission's legal notice (https://commission.europa.eu/legal-notice_en) says reuse of Commission documents is allowed with credit; that notice covers Commission documents, "
    "and the EUR-Lex legal notice page that would cover the Official Journal could not be fetched, so the licence of this file is not verified.",
    "Book 2 Chapter 31", local="/stuff/tmp/claude/claude-1000/-stuff-git-assembly-first-programming/9213a270-bfc3-42e5-9db9-41b727bc0f79/scratchpad/legal/eu_3e59c9")

add("us-17usc107", "17 U.S.C. 107, fair use (US Code 2023 edition, govinfo)", "commit", "legal/us-17usc107.htm",
    "https://www.govinfo.gov/content/pkg/USCODE-2023-title17/html/USCODE-2023-title17-chap1-sec107.htm",
    "US Government work (public domain, 17 U.S.C. 105)", PD, "Book 2 Chapter 31", local="/stuff/tmp/claude/claude-1000/-stuff-git-assembly-first-programming/9213a270-bfc3-42e5-9db9-41b727bc0f79/scratchpad/legal/us-17usc107.htm")
add("van-buren", "Van Buren v. United States, 593 U.S. ___ (2021), No. 19-783, slip opinion (supremecourt.gov)", "owner",
    "legal/van-buren-v-united-states-2021.pdf", "https://www.supremecourt.gov/opinions/20pdf/19-783_k53l.pdf",
    "US court opinion; no licence statement on the file",
    "The PDF states no licence. The opinion is a work of the US Supreme Court; the syllabus is the Reporter of Decisions' headnote and, as the PDF says, 'constitutes no part of the opinion of the Court'. "
    "Stored as a preservation copy on the repository owner's decision.", "Book 2 Chapter 31", local="/stuff/tmp/claude/claude-1000/-stuff-git-assembly-first-programming/9213a270-bfc3-42e5-9db9-41b727bc0f79/scratchpad/legal/van-buren-v-united-states-2021.pdf")
add("sega-accolade", "Sega Enterprises Ltd. v. Accolade, Inc., 977 F.2d 1510 (9th Cir. 1992), as published by Public.Resource.Org", "owner",
    "legal/sega-v-accolade-1992.html", "https://law.resource.org/pub/us/case/reporter/F2/977/977.F2d.1510.92-15655.html",
    "US court opinion; no licence statement on the file",
    "The page carries no licence statement; it is Public.Resource.Org's copy of the reporter text ('Transformed by Public.Resource.Org'). Stored as a preservation copy on the repository owner's decision.",
    "Book 2 Chapter 31", local="/stuff/tmp/claude/claude-1000/-stuff-git-assembly-first-programming/9213a270-bfc3-42e5-9db9-41b727bc0f79/scratchpad/legal/sega-v-accolade-1992.html")

NOT_CACHED = [
    ("Project Zero vulnerability disclosure policy; CERT Guide to Coordinated Vulnerability Disclosure; ISO/IEC 29147", "Fetched or cited by Book 2 Chapter 31 (the first two were fetched on 2026-11-17 from googleprojectzero.blogspot.com and certcc.github.io/CERT-Guide-to-CVD; ISO/IEC 29147 is a paid standard and was not read). Their licences were not checked, so nothing is stored."),
    ("man pages (man7.org, 45 links)", "Shipped with Ubuntu: `man 2 write` etc. The text cites man7.org for a stable URL."),
    ("sourceware.org / gcc.gnu.org HTML pages", "Covered by the cached GNU PDFs above (same text)."),
    ("Arm Architecture Reference Manual (developer.arm.com ddi0487)", "Arm's terms do not allow redistribution; the page is a moving 'latest' HTML target, so there is nothing stable to hash."),
    ("AMD64 Architecture Programmer's Manual (amd.com)", "amd.com serves the PDFs (https://www.amd.com/content/dam/amd/en/documents/processor-tech-docs/programmer-references/24592.pdf, 24593, 24594, 26568, 26569) as HTTP 404 to scripts (bot protection); not fetched, and no mirrors are used."),
    ("wiki.osdev.org (3 pages)", "The site is behind a bot challenge (HTTP 403 to curl); not fetched, nothing stored."),
    ("docs.python.org, doc.rust-lang.org/std, ziglang.org/documentation, qemu.org, nasm.us HTML, lldb/llvm HTML, strace.io", "Version-moving web docs (Python PSF licence, Zig MIT, QEMU GPL): cited online; the matching sources are only cached above where listed."),
    ("learn.microsoft.com pages", "Their Markdown sources are cached above (CC-BY-4.0); the rendered pages stay online."),
    ("Books and journal pages (Knuth TAOCP, informit.com, research.google blog, Cornell LII 17 USC 1201, EUR-Lex 2009/24/EC, unicode.org)", "Copyrighted, or legal texts that are better read at their official site."),
]


import glob, re

# What each entry is looked for as in the books' text (regular expressions); "cited by" is computed from this,
# so it never claims a citation that is not in the repository.
NEEDLES = {
    "gnu-as": r"binutils/docs/as", "gnu-ld": r"binutils/docs/ld", "gnu-binutils": r"binutils/docs/binutils",
    "gnu-gdb": r"gdb/current/onlinedocs", "gnu-gcc": r"gcc\.gnu\.org/onlinedocs", "gnu-make": r"software/make/manual",
    "nasm": r"nasm\.us/doc", "riscv-isa": r"riscv\.org/technical/specifications|riscv-isa",
    "riscv-psabi": r"riscv-elf-psabi-doc", "riscv-psabi-pdf": r"riscv-elf-psabi-doc", "riscv-sbi": r"riscv-sbi-doc",
    "riscv-asm": r"riscv-asm-manual", "arm-aapcs64": r"aapcs64", "ms-pe": r"win32/debug/pe-format",
    "ms-x64cc": r"x64-calling-convention", "ms-x64sw": r"x64-software-conventions", "ms-entry": r"entry-entry-point",
    "ms-subsystem": r"subsystem-specify", "ms-readfile": r"nf-fileapi-readfile", "ms-writefile": r"nf-fileapi-writefile",
    "ms-exitprocess": r"nf-processthreadsapi-exitprocess", "ms-getstdhandle": r"console/getstdhandle",
    "llvm-codegen": r"docs/CodeGenerator", "llvm-mc": r"CommandGuide/llvm-mc", "llvm-nm": r"CommandGuide/llvm-nm",
    "llvm-objcopy": r"CommandGuide/llvm-objcopy", "llvm-objdump": r"CommandGuide/llvm-objdump",
    "llvm-riscv": r"docs/RISCVUsage", "clang-asan": r"AddressSanitizer", "lld-windows": r"windows_support",
    "lldb-map": r"lldb\.llvm\.org/use/map", "lldb-tutorial": r"lldb\.llvm\.org/use/tutorial",
    "ghidra-start": r"GettingStarted", "ghidra-cheat": r"CheatSheet", "splitmix64": r"splitmix64",
    "rust-ref-abi": r"doc\.rust-lang\.org/reference/abi", "rust-ref-type-layout": r"reference/type-layout",
    "rust-ref-items-external-blocks": r"reference/items/external-blocks",
    "intel-sdm": r"intel-sdm|cdrdv2\.intel|Software Developer", "avr-datasheet": r"DS40002061A", "avr-iset": r"DS40002198",
    "elf-spec": r"refspecs\.linuxfoundation\.org/elf", "i386-psabi": r"intel386-psABI", "x86-64-abi": r"x86-64-abi|x86-psabi",
    "linux-syscall64": r"syscall_64\.tbl", "linux-syscall32": r"syscall_32\.tbl", "arxiv-1402": r"1402\.6246",
    "arxiv-1805": r"1805\.10941", "jss-xorshift": r"v008i14", "ctyme-int-10": r"intr/int-10", "ctyme-int-13": r"intr/int-13",
    "ctyme-int-16": r"intr/int-16",
}
for _n in (768, 1950, 1951, 1952, 3629, 9112, 9293):
    NEEDLES[f"rfc{_n}"] = rf"RFC[ -]?{_n}\b"
for _f in ("install", "basic-commands", "compare-versions", "filesystems", "setup-environment", "troubleshooting"):
    NEEDLES["ms-wsl-" + _f] = r"windows/wsl/" + _f.replace("-", "/", 1) if _f == "setup-environment" else r"windows/wsl/" + _f


def citers(id):
    pat = NEEDLES.get(id)
    if not pat:
        return "(licence text)"
    rx = re.compile(pat)
    root = os.path.dirname(os.path.dirname(HERE))
    hits = set()
    for g in ("chapters/*/README.md", "appendices/*.md", "book_002/chapters/*/README.md", "book_002/appendices/*.md",
              "book_003/chapters/*/README.md", "reference/resources.md", "outlines/*.md"):
        for p in glob.glob(os.path.join(root, g)):
            if rx.search(open(p, errors="replace").read()):
                rel = os.path.relpath(p, root).split("/")
                if rel[0] == "chapters": hits.add("Book 1 Ch " + rel[1][:2])
                elif rel[0] == "book_002" and rel[1] == "chapters": hits.add("Book 2 Ch " + rel[2][:2])
                elif rel[0] == "book_003": hits.add("Book 3 Ch " + rel[2][:2])
                elif rel[0] == "appendices": hits.add("Book 1 " + rel[1].split("-")[0] + " (appendix)")
                elif rel[0] == "book_002": hits.add("Book 2 appendix " + rel[2].split("-")[0])
                elif rel[0] == "outlines": hits.add("outline " + rel[1][:-3])
                else: hits.add(rel[-1])
    return ", ".join(sorted(hits)) if hits else "not cited in the text today (kept for the books' sources list)"


def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def curl(url, out):
    for attempt in (1, 2):
        r = subprocess.run(["curl", "-sS", "--fail", "--location", "--max-time", "240", "-o", out, url],
                           capture_output=True, text=True)
        if r.returncode == 0:
            return None
        err = r.stderr.strip().splitlines()[-1] if r.stderr.strip() else f"curl exit {r.returncode}"
        time.sleep(2)
    return err


def main():
    rows = []
    for e in E:
        base = HERE
        path = os.path.join(base, e["dest"])
        os.makedirs(os.path.dirname(path), exist_ok=True)
        err = None
        if not os.path.exists(path) or os.path.getsize(path) == 0:
            if e["local"]:
                shutil.copy(e["local"], path)
            else:
                err = curl(e["url"], path)
                if err and os.path.exists(path):
                    os.remove(path)
        if os.path.exists(path):
            e["sha"], e["size"], e["status"] = sha(path), os.path.getsize(path), "ok"
            # a challenge page or an error body is not a manual
            if e["dest"].endswith(".pdf") and open(path, "rb").read(5) != b"%PDF-":
                e["status"] = "FAILED: not a PDF"
        else:
            e["sha"], e["size"], e["status"] = "", 0, "FAILED: " + (err or "missing")
        e["cited"] = citers(e["id"])
        rows.append(e)
        print(f'{e["status"][:6]:6} {e["id"]:28} {e["size"]:>10}', file=sys.stderr)
    with open(os.path.join(HERE, "MANIFEST.tsv"), "w") as f:
        f.write("# id\tmode\tdest\tsha256\tsize\turl\tstatus\n")
        for e in rows:
            f.write("\t".join([e["id"], e["mode"], e["dest"], e["sha"], str(e["size"]), e["url"], e["status"]]) + "\n")
    perm = [e for e in rows if e["mode"] == "commit"]
    own = [e for e in rows if e["mode"] == "owner"]
    tot = sum(e["size"] for e in rows)
    LINE_OWN = "free download from vendor; redistribution not explicitly granted (committed on the repository owner's decision)"
    with open(os.path.join(HERE, "MANIFEST.md"), "w") as f:
        f.write("# Manuals manifest\n\nGenerated by `gen_manifest.py` (do not edit by hand). Policy: [README.md](README.md). "
                "`MANIFEST.tsv` is the machine-readable copy that `fetch.sh` reads.\n\n")
        f.write(f"All {len(rows)} stored files: {tot/1e6:.1f} MB. Each entry states its licence status in one line.\n\n")
        f.write(f"## A. Permissive licence ({len(perm)} files, {sum(e['size'] for e in perm)/1e6:.1f} MB)\n\n")
        for e in perm:
            f.write(f"### {e['title']}\n- file: `{e['dest']}` ({e['size']:,} bytes), sha256 `{e['sha']}`\n- source: <{e['url']}>\n"
                    f"- licence status: **permissive licence: {e['licence']}**\n- evidence: {e['evidence']}\n"
                    f"- cited by: {e['cited']}\n- fetch status: {e['status']}\n\n")
        f.write(f"## B. Vendor documents ({len(own)} files, {sum(e['size'] for e in own)/1e6:.1f} MB)\n\n")
        for e in own:
            f.write(f"### {e['title']}\n- file: `{e['dest']}` ({e['size']:,} bytes), sha256 `{e['sha']}`\n- source: <{e['url']}>\n"
                    f"- licence status: **{LINE_OWN}** ({e['licence']})\n- note: {e['evidence']}\n"
                    f"- cited by: {e['cited']}\n- fetch status: {e['status']}\n\n")
        f.write("## C. Cited but not stored\n\n")
        for a, b in NOT_CACHED:
            f.write(f"- **{a}**: {b}\n")
    commit = rows
    bad = [e["id"] for e in rows if e["status"] != "ok"]
    print(f"stored {len(rows)} files {tot/1e6:.1f} MB (permissive {len(perm)}, vendor {len(own)}); failures: {bad}", file=sys.stderr)


if __name__ == "__main__":
    main()
