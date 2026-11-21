# Appendix B — Ghidra: installation and workflow

This appendix is the reference for the tool that Book 2 uses most. Every statement about what Ghidra *requires*, *contains* or *offers* comes from the documentation **shipped inside the Ghidra 12.2 distribution** (`GettingStarted.md`, `docs/CheatSheet.html`, `support/analyzeHeadlessREADME.html`, `support/launch.sh`) or from the project's GitHub page, and is re-checked by the tests of Chapter 2 against a real installation. Two things in it come from running Ghidra headless on the author's machine: the troubleshooting entries marked *(found here)*, and the walk-through of the book's helper script in [Chapter 2](../chapters/02-building-the-analysis-workbench/README.md). **There was no display session where this book was written**, so everything about the graphical CodeBrowser (§B.4) is taken from the official documentation and is labeled as such; none of it was run.

Official sources: the project page, [github.com/NationalSecurityAgency/ghidra](https://github.com/NationalSecurityAgency/ghidra) (source, issues, and the *Releases* page with the downloads), and [ghidra-sre.org](https://ghidra-sre.org/). The Linux and WSL setup is Book 1's [Appendix A](../../book_001/appendices/A-linux-wsl-setup.md), shared by all three books.

## B.1 What it needs

From `GettingStarted.md` (version 12.2):

- **Java 25, 64-bit, a Runtime and *Development Kit* (a JDK).** The page names two sources of free long-term-support builds: Adoptium Temurin and Amazon Corretto. *A JRE is not enough*, and neither is an older JDK: on Ubuntu the packages are `openjdk-25-jdk` or `openjdk-25-jdk-headless`.
- **Python 3** (3.9 to 3.15), for the optional Python features (PyGhidra, the debugger).
- **4 GB of RAM** and **1 GB of disk** for the installed program ("dual monitors strongly suggested").
- Platforms: Windows 10 (build 1809 or later), Linux, macOS 10.13 or later.

Ghidra does not use an installer: the distribution is a zip file that you extract anywhere ("Do not extract Ghidra on top of an existing installation"). No administrator rights are needed, and removing it is deleting the directory. It keeps some caches and temporary files outside its own directory (location configurable in `support/launch.properties`).

## B.2 Installing on Linux

1. **Install a JDK 25.** `sudo apt install openjdk-25-jdk-headless` (headless is enough for the book's command-line use; the graphical CodeBrowser needs a desktop session, so on a desktop install `openjdk-25-jdk`). Check with `javac -version`: it must print 25 or later.
2. **Download** the release zip from the Releases page of the GitHub project: `ghidra_12.2_PUBLIC_20261016.zip` (about 570 MB). For example:

```console
$ mkdir ghidra-dl && cd ghidra-dl
$ curl -L -O https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.2_build/ghidra_12.2_PUBLIC_20261016.zip
```

3. **Verify the download.** GitHub shows a SHA-256 digest for each release file. When this book was written it was `2c2cd776db3c1f6a097ba418922378ac3649cadd5e844a6f5f088ae628a7be67`:

```console
$ echo "2c2cd776db3c1f6a097ba418922378ac3649cadd5e844a6f5f088ae628a7be67  ghidra_12.2_PUBLIC_20261016.zip" | sha256sum -c
ghidra_12.2_PUBLIC_20261016.zip: OK
```

   A tool you will point at hostile files should itself be verified. If the digest differs, stop and download again from the project's page.

4. **Extract** it where you keep tools, and name the directory the scripts will use:

```console
$ unzip -q ghidra_12.2_PUBLIC_20261016.zip -d ~/tools
$ export GHIDRA_INSTALL_DIR=~/tools/ghidra_12.2_PUBLIC     # add this line to ~/.bashrc
$ "$GHIDRA_INSTALL_DIR/support/analyzeHeadless" 2>&1 | head -3
```

If the last command prints a usage message, Ghidra found its JDK. If it prints an `ERROR:` line, see §B.7. (Book 2's helper, `book_002/tools/ghidra.sh`, reads `GHIDRA_INSTALL_DIR`.)

## B.3 Starting it

- **Graphical:** `"$GHIDRA_INSTALL_DIR/ghidraRun"` (needs a desktop session: on WSL 2 with graphical-application support, or in a virtual machine with a desktop). The launcher runs in the background; if it fails with *"Exited with error. Run in foreground (fg) mode for more details"*, set `LAUNCH_MODE=fg` in the script you ran, or use `support/ghidraDebug`, which also shows the error (debug mode listens on `127.0.0.1:18001` by default).
- **Headless (command line, no window):** `support/analyzeHeadless`. This is what Book 2's tests use, because it is scriptable and needs no display. §B.6.

## B.4 The graphical workflow (from the official documentation)

*Not run where this book was written; the steps and key names below are from `docs/CheatSheet.html` and the project's help.*

1. **Create a project:** File → New Project (Ctrl+N). A project is a directory Ghidra uses to store the programs you import and everything you learn about them. Use a *non-shared* project.
2. **Import a program:** File → Import File (`I`). Ghidra identifies the format and processor ("language") and offers to open the program in the **CodeBrowser**, its main tool.
3. **Analyze:** when asked, accept auto-analysis. Ghidra runs a list of analyzers (disassembly, function discovery, data types, the decompiler's switch analysis, and so on). You can run it again later and choose analyzers.
4. **Read and annotate.** The windows this book uses (Window menu):

| Window | What it shows | Shortcut (cheat sheet) |
|---|---|---|
| **Listing** | the disassembly, with addresses, bytes, labels and comments (the central window) | |
| **Decompiler** | C-like pseudocode for the function under the cursor | Ctrl+E |
| **Symbol Tree** | functions, labels, imports, exports, classes, as a tree | |
| **Symbol Table**, **Symbol References** | the same symbols as a sortable table; where a symbol is used | |
| **Data Type Manager** | the types Ghidra knows (and the structures you create) | |
| **Function Graph** | the control flow of the current function as blocks and edges | |
| **Memory Map** | the sections and their addresses and permissions | |
| **Bytes** (Byte Viewer) | raw bytes | |
| **Bookmarks** | places you or the analyzers marked | Ctrl+B |
| **Script Manager** | the scripts Ghidra ships and the ones you write | |

5. **Save** the program (Ctrl+S) and the project; Ghidra keeps your renames, comments and types with it.

### Keyboard shortcuts

From the official `CheatSheet.html` (on macOS, Ctrl is replaced by Command; "context" means the thing the cursor is on):

| Action | Key | Context |
|---|---|---|
| Import file | `I` | project window |
| Go to address or label | `G` | anywhere in the CodeBrowser |
| Disassemble | `D` | at undefined bytes |
| Clear code or data | `C` | listing |
| Add or edit a label; rename a function | `L` | at an address, label or function name |
| Rename a variable | `L` | in the Decompiler |
| Retype a variable | Ctrl+L | in the Decompiler |
| Define data (choose a type) | `T` | listing |
| Repeat the last data type | `Y` | listing |
| Make a pointer / an array | `P` / `[` | on data |
| Cycle byte, word, dword, qword | `B` | on data |
| Cycle char, string, unicode | `'` | on data |
| Create a structure from a selection | Shift+`[` | selection of data |
| Show references to the item | (context menu: References → Show References to) | |
| Back / forward in navigation history | Alt+← / Alt+→ | |
| Next / previous function | Ctrl+↓ / Ctrl+↑ | |
| Search memory | `S` | |
| Search program text | Ctrl+Shift+E | |
| Patch an instruction (assemble) | Ctrl+Shift+G | at an instruction |
| Undo / redo | Ctrl+Z / Ctrl+Shift+Z | |
| Set a key binding (hover over an action) | F4 | |
| Help for the action under the pointer | F1 | |

You can change any binding in Edit → Tool Options → Key Bindings.

## B.5 What "analysis" did and did not do

The auto-analysis output is **hypotheses**, not facts. Function boundaries, data types and the decompiler's variable names (`param_1`, `iVar1`) are Ghidra's best guesses; the decompilation is a *view* of the machine code, and it can be wrong, especially for hand-written assembly, obfuscated code and unusual compiler output. The habit of this book: **check what the decompiler says against the disassembly, and against a run** (Chapter 8).

## B.6 Headless analysis

The usage line, from `support/analyzeHeadlessREADME.html`:

```text
analyzeHeadless <project_location> <project_name>[/<folder_path>]
    [[-import [<directory>|<file>]+] | [-process [<project_file>]]]
    [-preScript <ScriptName> [<arg>]*] [-postScript <ScriptName> [<arg>]*]
    [-scriptPath "<path1>[;<path2>...]"] [-propertiesPath ...]
    [-scriptlog <file>] [-log <file>] [-overwrite] [-mirror] [-recursive [<depth>]]
    [-readOnly] [-deleteProject] [-noanalysis] [-processor <languageID>] [-cspec <compilerSpecID>]
    [-analysisTimeoutPerFile <seconds>] [-max-cpu <cores>] ...
```

Book 2's helper `book_002/tools/ghidra.sh BINARY functions | decompile NAME | strings` runs this with a throw-away project (`-deleteProject`), the book's scripts in `book_002/tools/ghidra-scripts/` (`-scriptPath`, `-postScript`), and prints only what the script printed. A **script** is a Java (or Python) class that extends `GhidraScript`; it has the loaded program in `currentProgram` and prints with `println`. Ghidra compiles Java scripts on the fly with the JDK, which is the second reason it needs a JDK and not a JRE. The scripts shipped with Ghidra, and the API (`docs/GhidraAPI_javadoc.zip`), are the documentation to read before writing your own.

Timing on the author's machine: about 5 seconds for a 16 KB binary (Chapter 2).

## B.7 Troubleshooting

| What you see | What it means and what to do |
|---|---|
| `ERROR: Unable to prompt user for JDK path, no TTY detected.` *(found here)* | The launcher found a `java` on the PATH but no JDK of the required version (25 for Ghidra 12.2), and it wanted to ask you for a path but has no terminal (it was run by a script). Here it happened with a JRE 25 installed and a JDK 21: `javac -version` printed 21. `sudo apt install openjdk-25-jdk-headless` fixed it. The message is printed by `support/launch.sh`. |
| `ERROR: Failed to find a supported JDK.` | Same family: no usable JDK. The official text: the launch script uses the `java` on the PATH or in `JAVA_HOME` to *find* a JDK; install a supported one (see §B.1) or set `JAVA_HOME`. |
| *The 'java' command could not be found in your PATH or with JAVA_HOME.* | No Java at all on the path. Install a JDK 25. |
| *Exited with error. Run in foreground (fg) mode for more details.* | The graphical launcher failed quietly. `LAUNCH_MODE=fg` or `support/ghidraDebug` (§B.3). |
| The script runs but prints nothing; the log says it executed *someone else's* script *(found here)* | Ghidra searches its own script directories as well as yours, and a script with the **same class name** as a shipped one may be the one that runs. The first version of Book 2's `ListFunctions.java` collided with `Ghidra/Features/FunctionID/ghidra_scripts/ListFunctions.java`. The book's scripts are prefixed `Re` for this reason. |
| `ERROR REPORT: Found conflicting program file in project: /NAME` and `Import failed` *(found here)* | You imported the same program into an existing project. `-overwrite` replaces it (Ghidra then reports `Removed conflicting program file from project`); `-deleteProject` makes the project a throw-away that is deleted when the run ends (what `ghidra.sh` uses); or use a new project name. |
| The analysis never ends on a big binary | `-analysisTimeoutPerFile <seconds>`, or `-noanalysis` when you only want the import and a script. |
| The Decompiler shows garbage for one function | The function boundary may be wrong: look at the Listing, fix the function (`D`, `C`, or delete and re-create it), and decompile again. |

## B.8 Sources

- `GettingStarted.md` in the Ghidra distribution (requirements, installation, Java notes, launching, troubleshooting).
- `docs/CheatSheet.html` (key bindings and menu paths).
- `support/analyzeHeadlessREADME.html` (headless options and examples).
- `docs/GhidraAPI_javadoc.zip` (the API for scripts).
- The project repository and releases: [github.com/NationalSecurityAgency/ghidra](https://github.com/NationalSecurityAgency/ghidra).
