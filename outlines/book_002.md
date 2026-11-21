Book 2 — Reverse Engineering: Understanding Programs from the Inside Out
Purpose
The second book builds on the assembly and low-level programming foundations established in Book 1. Instead of learning how to write programs from scratch, readers learn how to investigate programs that already exist.

The goal is to teach a repeatable process for understanding unfamiliar executables: identifying their structure, examining their instructions, tracing their behavior, recovering data structures and interfaces, and documenting what they discover.

The book will be Linux-first, with a substantial native Windows section. Ghidra will be the primary reverse-engineering environment.

The book should emphasize practical investigation rather than simply explaining tools. Readers should regularly inspect real programs, form hypotheses, test those hypotheses, and document their findings.
Prerequisites
Readers should have completed Book 1 or possess equivalent knowledge of:
- x86-64 assembly fundamentals.
- Registers, memory, the stack, and calling conventions.
- Basic programming concepts and data structures.
- Linux command-line usage.
- Basic C familiarity is helpful but not mandatory.
- Basic understanding of compiling and linking programs.
Documentation and research philosophy
Follow the same documentation philosophy as Book 1.

Prioritize:
1. Official processor manuals and architecture specifications.
2. Executable format specifications, such as ELF and PE/COFF documentation.
3. Official operating-system documentation and manuals.
4. Official Ghidra, debugger, and tool documentation.
5. Official project source code, tests, and build documentation.
6. Technical papers and whitepapers.
7. Secondary articles and blogs when primary sources are unavailable or insufficient.
Readers should learn how to locate authoritative documentation and verify conclusions rather than relying on someone else's interpretation.
Tools and environment
Primary tool:

- Ghidra.

Linux investigation tools:
- GDB.
- file.
- readelf.
- objdump.
- nm.
- strings.
- ar.
- strace.
- ltrace.
- xxd, od, and hexdump.
- Wireshark and tshark.
- QEMU.
Windows investigation tools:
- Ghidra.
- WinDbg.
- Windows SDK debugging and inspection tools.
- Sysinternals Suite.
- x64dbg as an optional alternative debugger.
Windows analysis should take place in a native Windows virtual machine. Wine may be useful for compatibility experiments, but it should not be treated as a replacement for investigating a program running in its intended Windows environment.

The book should also teach safe analysis practices:
- Use disposable virtual machines.
- Take snapshots before experiments.
- Use restricted networking when investigating unknown software.
- Prefer unprivileged accounts.
- Keep analysis environments separate from personal systems.
- Understand that virtualization is not an absolute security boundary.

Part I — First Contact
Chapter 1: What Is Reverse Engineering?
- What reverse engineering means in software.
- Why reverse engineering is useful.
- Understanding programs without source code.
- Static analysis versus dynamic analysis.
- Reverse engineering versus debugging.
- Reverse engineering versus vulnerability research.
- Ethical and legal considerations.
- Establishing an investigation workflow.
Chapter 2: Building the Analysis Workbench
- Installing and configuring Ghidra.
- Setting up GDB.
- Installing supporting Linux utilities.
- Preparing a Linux virtual machine.
- Preparing a Windows virtual machine.
- Creating snapshots and disposable test environments.
- Organizing samples, notes, and analysis results.
- Recording versions, hashes, and build information.
Chapter 3: Identifying an Executable
- Identifying file types.
- Recognizing ELF executables.
- Recognizing PE executables.
- Identifying architectures and bitness.
- Recognizing shared libraries.
- Understanding stripped and unstripped binaries.
- Detecting static and dynamic linking.
- Recognizing packed or compressed executables.
- Determining whether a binary is managed or native.
Chapter 4: Reading Disassembly
- Machine instructions and their representation.
- Registers and instruction operands.
- Memory addressing.
- Stack operations.
- Conditional branches.
- Function calls and returns.
- Common compiler-generated patterns.
- Recognizing familiar assembly structures.
- Relating disassembly to source-level concepts.
Chapter 5: Reading C and C++
- Why the decompiler's output is C, and why it is a hypothesis about the assembly.
- Types, sizes and signedness: how the instructions show them; Ghidra's type names.
- Declarations, operators, and short-circuit logic as control flow.
- Pointers, arrays, strings and pointer arithmetic: recovering element sizes from scales.
- Structures, unions and enums: fields as pointer-plus-offset expressions.
- Decisions, loops and switch statements; the shapes the decompiler writes for them.
- Functions, calls, recursion and function pointers.
- A routine for reading a decompiled function; Ghidra's C notation in one table.
- C++ in a binary: mangled names, this, constructors, new and delete, vtables and virtual calls.
Chapter 6: Working in Ghidra
- Creating a project.
- Importing binaries.
- Understanding automatic analysis.
- Navigating the listing and decompiler.
- Identifying functions.
- Renaming symbols.
- Creating labels and comments.
- Defining data types.
- Cross-references.
- Function graphs.
- Managing and documenting an investigation.
Chapter 7: Recognizing Compiler Output
- How compilers transform source code.
- GCC and Clang output patterns.
- MSVC output patterns.
- Optimization and its effects.
- Inlining.
- Dead-code elimination.
- Register allocation.
- Stack frame variations.
- Recognizing compiler-generated functions.
- Why decompiled output does not necessarily resemble the original source.

Part II — Understanding Program Behavior
Chapter 8: Static Analysis
- Examining a program without executing it.
- Identifying strings and constants.
- Finding imported and exported symbols.
- Locating interesting functions.
- Following cross-references.
- Identifying library dependencies.
- Recognizing common programming patterns.
- Building an initial hypothesis about program behavior.
Chapter 9: Dynamic Analysis with GDB
- Starting and controlling a program.
- Breakpoints and watchpoints.
- Stepping through instructions.
- Examining registers.
- Inspecting memory.
- Examining the stack.
- Following function calls.
- Observing program state.
- Comparing runtime behavior with static analysis.
Chapter 10: Following Data Through a Program
- Tracking values between functions.
- Understanding parameters and return values.
- Following pointers.
- Identifying buffers.
- Understanding stack and heap data.
- Recognizing input-processing pipelines.
- Tracking data transformations.
- Identifying where data originates and where it is consumed.
Chapter 11: Recovering Functions and Interfaces
- Recognizing function boundaries.
- Identifying calling conventions.
- Recovering function parameters.
- Determining return types.
- Identifying callbacks.
- Recognizing function pointers.
- Understanding indirect calls.
- Reconstructing likely function prototypes.
- Documenting recovered interfaces.
Chapter 12: Reconstructing Data Structures
- Recognizing arrays and structures.
- Identifying linked lists.
- Understanding trees and hash tables.
- Recovering structure layouts.
- Recognizing unions and tagged data.
- Understanding alignment and padding.
- Identifying object-like layouts.
- Using Ghidra data types to improve analysis.
Chapter 13: Control Flow and Program State
- Understanding control-flow graphs.
- Identifying state machines.
- Recognizing loops and branches.
- Following error-handling paths.
- Identifying initialization and cleanup.
- Understanding global state.
- Recognizing dispatch tables.
- Reconstructing program logic from machine instructions.
Chapter 14: System and Library Interfaces
- Understanding system calls.
- Identifying library calls.
- Using strace to observe system interactions.
- Using ltrace to observe library calls.
- Understanding file operations.
- Understanding process creation.
- Observing memory allocation.
- Identifying network activity.
- Connecting runtime observations to static analysis.

Part III — Executable Formats and Runtime Behavior
Chapter 15: ELF Internals
- ELF file structure.
- ELF headers.
- Program headers.
- Section headers.
- Symbol tables.
- Relocations.
- Dynamic linking information.
- Shared objects.
- Position-independent executables.
- Examining ELF files with Binutils.
Chapter 16: PE/COFF Internals
- PE file structure.
- DOS and PE headers.
- Sections.
- Imports and exports.
- Relocations.
- Resources.
- Debug information.
- DLL structure.
- Examining PE files with Windows tools and Ghidra.
Chapter 17: Linking and Runtime Resolution
- Static linking.
- Dynamic linking.
- Symbol resolution.
- Shared libraries and DLLs.
- Loaders.
- Relocations.
- Runtime library behavior.
- Environment-dependent execution.
- Understanding what happens before main or the equivalent entry point.
Chapter 18: Managed and Virtual-Machine Programs
- Native versus managed execution.
- .NET assemblies and IL.
- Java class files and JVM bytecode.
- Python bytecode.
- Virtual-machine execution.
- Just-in-time compilation.
- Ahead-of-time compilation.
- Recognizing when traditional native disassembly is insufficient.
- Understanding the additional layers introduced by runtimes.

Part IV — Native Windows Investigation
Chapter 19: Building a Windows Analysis Environment
- Installing Windows in a virtual machine.
- Configuring debugging tools.
- Installing Sysinternals.
- Configuring WinDbg.
- Setting up x64dbg as an optional alternative.
- Working with symbols.
- Examining Windows executables.
- Preparing safe test environments.
Chapter 20: Native Windows Debugging
- Starting and attaching to processes.
- Breakpoints.
- Stepping through instructions.
- Examining registers and memory.
- Stack inspection.
- Exception handling.
- Debugging DLLs.
- Following Windows API calls.
- Comparing debugging workflows with GDB.
Chapter 21: Understanding Windows APIs and Runtime Behavior
- Windows API fundamentals.
- Win32.
- Kernel32 and KernelBase.
- Ntdll.
- User32 and GDI.
- Handles and object management.
- Registry access.
- File and process operations.
- DLL loading.
- Windows calling conventions.
- Observing API interactions.
Chapter 22: Investigating Windows Applications
- Console applications.
- GUI applications.
- Windows message loops.
- Window creation and management.
- Resources and embedded data.
- Event-driven behavior.
- Common application patterns.
- Identifying dependencies.
- Following execution through Windows libraries.
Chapter 23: Comparing Linux and Windows Builds
- Comparing program architectures.
- System V AMD64 ABI versus Microsoft x64 ABI.
- ELF versus PE.
- Linux system calls versus Windows APIs.
- Shared libraries versus DLLs.
- Comparing equivalent functionality.
- Identifying platform-specific implementation choices.
- Understanding portability at the binary level.

Part V — Files, Protocols, and Firmware
Chapter 24: Reverse Engineering Binary File Formats
- Recognizing file headers.
- Identifying fields and structures.
- Endianness.
- Length fields.
- Checksums.
- Compression.
- Versioning.
- Recovering undocumented formats.
- Creating a format specification.
- Building a parser to verify the specification.
Chapter 25: Reverse Engineering Network Protocols
- Understanding network communication.
- TCP and UDP behavior.
- Capturing traffic with Wireshark.
- Examining packet structures.
- Identifying protocol fields.
- Recognizing request-response patterns.
- Understanding framing and serialization.
- Reconstructing undocumented protocols.
- Building a protocol specification.
- Testing an independent implementation.
Chapter 26: Firmware and Embedded Reverse Engineering
- Understanding firmware images.
- Identifying architectures.
- Recognizing bootloaders.
- Examining embedded filesystems.
- Identifying compressed and encrypted regions.
- Recognizing memory maps.
- Understanding hardware interfaces.
- Examining firmware without physical hardware.
- Using QEMU where appropriate.
- Limitations of software-only investigation.
Chapter 27: Difficult Samples
- Stripped binaries.
- Statically linked programs.
- Packed executables.
- Obfuscated code.
- Anti-debugging behavior.
- Runtime code generation.
- Self-modifying code.
- Indirect control flow.
- Recognizing the limits of automated decompilation.
- Safe handling of suspicious samples.

Part VI — Clean-Room Reverse Engineering
Chapter 28: Clean-Room Principles
- What clean-room reverse engineering is.
- Why independent implementations matter.
- Separating observation from implementation.
- Avoiding accidental copying.
- Establishing project boundaries.
- Documenting the source of information.
- Understanding that clean-room procedures do not automatically guarantee legal compliance.
Chapter 29: Designing a Clean-Room Workflow
- Defining the behavior to reproduce.
- Establishing an analysis process.
- Recording observations.
- Producing behavioral specifications.
- Separating analysis and implementation responsibilities where appropriate.
- Maintaining provenance records.
- Establishing review procedures.
Chapter 30: Writing Behavioral Specifications
- Describing inputs and outputs.
- Documenting edge cases.
- Recording error behavior.
- Defining file-format compatibility.
- Documenting protocol behavior.
- Identifying observable side effects.
- Creating test cases from observations.
- Distinguishing known behavior from assumptions.
Chapter 31: Building an Independent Implementation
- Implementing from a behavioral specification.
- Reproducing interfaces.
- Matching file formats.
- Matching protocol behavior.
- Testing compatibility.
- Differential testing.
- Fuzzing.
- Documenting deviations.
- Maintaining independent implementation records.
Chapter 32: Legal and Ethical Boundaries
- Copyright and software licensing.
- Reverse-engineering restrictions.
- Interoperability.
- Security research.
- Responsible disclosure.
- Proprietary formats and interfaces.
- Jurisdictional differences.
- When professional legal advice is necessary.

Part VII — Practical Capstone Projects
Each capstone should require readers to conduct an investigation, record evidence, and produce a final technical report.
Project 1: Investigate a Stripped Linux Utility
- Identify the executable.
- Examine its dependencies.
- Import it into Ghidra.
- Recover important functions.
- Observe runtime behavior.
- Document its architecture.
Project 2: Recover an Unknown File Format
- Examine sample files.
- Identify headers and structures.
- Compare multiple versions.
- Recover field meanings.
- Write a format specification.
- Implement a parser.
Project 3: Investigate a Native Windows Application
- Examine a PE executable.
- Identify dependencies.
- Analyze it in Ghidra.
- Debug it in WinDbg.
- Observe Windows API calls.
- Document its execution flow.
Project 4: Reconstruct an Undocumented Protocol
- Capture network traffic.
- Identify message boundaries.
- Recover protocol fields.
- Document the protocol.
- Implement a compatible client or server.
- Test interoperability.
Project 5: Clean-Room Reimplementation
- Select a bounded, observable behavior.
- Conduct an independent investigation.
- Write a behavioral specification.
- Implement the specification separately.
- Develop compatibility tests.
- Produce provenance and testing documentation.

Running Case Study
The book should use an established open-source Linux utility as a recurring example.

The target should ideally:
- Be commonly packaged by Linux distributions.
- Have an official source repository.
- Have an official manual or documentation.
- Be small enough to investigate in stages.
- Have meaningful system and library interactions.
- Ideally support both Linux and Windows.
curl is one possible candidate. Its command-line parsing, library interfaces, networking behavior, and cross-platform builds make it useful for studying several reverse-engineering concepts.

However, the book should not attempt to reverse engineer the entirety of a large project. Instead, it should select bounded features and investigate them progressively.

For reproducibility, pin the exact version, source revision, compiler, build configuration, and relevant dependencies.
Appendices
- Ghidra installation and workflow.
- x86-64 instruction reference.
- System V AMD64 calling convention.
- Microsoft x64 calling convention.
- ELF reference.
- PE/COFF reference.
- GDB reference.
- WinDbg reference.
- Sysinternals reference.
- Compiler-generated code patterns.
- Common data structures.
- Binary format investigation worksheet.
- Protocol investigation worksheet.
- Clean-room provenance template.
- Behavioral specification template.
- Reverse-engineering report template.
Expected Outcome
By the end of Book 2, readers should be able to approach an unfamiliar executable and conduct a disciplined investigation.

They should understand how to:
- Identify executable formats and architectures.
- Use Ghidra to investigate native programs.
- Read disassembly and interpret decompiler output.
- Verify static findings through dynamic analysis.
- Recover functions, interfaces, and data structures.
- Understand ELF and PE executables.
- Investigate Linux and Windows programs in their native environments.
- Analyze binary formats and network protocols.
- Produce behavioral specifications.
- Plan and document clean-room implementations.
