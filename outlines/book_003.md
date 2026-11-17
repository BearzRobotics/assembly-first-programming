Book 3 — Systems Programming: Building the Software Beneath the Software
Purpose
The third book moves from understanding existing programs to building the software that supports operating systems and applications.

It should teach systems programming as a broad discipline, not simply kernel development.

Readers will build practical system components while learning how software interacts with operating systems, memory, processors, storage, networking, and hardware.

Zig will be the primary implementation language.

C should only be used where it serves a genuine purpose, such as:
- Interacting with a C-only library.
- Implementing or demonstrating a C ABI.
- Providing a compatibility shim.
- Comparing against a legacy C implementation.
Assembly should be reserved for operations that genuinely require architecture-specific instructions or entry points, such as:
- Processor startup.
- Interrupt entry and exit.
- Special register access.
- Small context-switch stubs.
- Other operations that cannot be adequately expressed in Zig.
Whenever C or assembly is used, the book should explain why it is necessary and keep the exception isolated.
Prerequisites
Readers should understand:
- Assembly fundamentals from Book 1.
- Reverse engineering and executable formats from Book 2.
- Basic data structures and algorithms.
- Linux command-line usage.
- Basic networking concepts.
- Basic programming experience.
Some chapters will revisit relevant concepts as needed.
Language and version policy
The book should pin a specific Zig release.

All code, build instructions, and standard-library references should be written for that release. The book should avoid relying on unpinned development-branch behavior.

Prioritize:
1. Official Zig documentation for the pinned version.
2. Official Zig standard-library documentation.
3. Official compiler and language source.
4. Operating-system manuals and documentation.
5. Standards and technical specifications.
6. Official project source code and tests.
7. Secondary articles when primary documentation is insufficient.
Readers should be taught to verify behavior against the actual version they are using.
Development environment and tools
The primary environment will be Linux.

Recommended tools include:
- Zig.
- GNU Binutils or LLVM tools.
- GDB or LLDB.
- QEMU.
- strace.
- readelf.
- objdump.
- nm.
- ar.
- mtools.
- dosfstools.
- iproute2.
- iputils.
The book should favor Zig's build system for Zig projects rather than introducing unnecessary build-system dependencies.

Tool selection should be driven by the project being built.

Part I — The Systems Programming Environment
Chapter 1: What Is Systems Programming?
- What distinguishes systems programming from application programming.
- The relationship between applications, libraries, runtimes, operating systems, and hardware.
- System interfaces.
- Resource management.
- Reliability and failure.
- Performance and efficiency.
- Portability.
- Understanding the software stack.
Chapter 2: Understanding the Operating System Interface
- Kernel and userspace.
- System calls.
- System libraries.
- Process boundaries.
- File descriptors.
- Memory protection.
- Permissions.
- Environment variables.
- Linux system interfaces.
- Man pages and kernel documentation.
Chapter 3: Zig for Systems Programming
- Zig language fundamentals relevant to systems work.
- Explicit memory management.
- Allocators.
- Error handling.
- Compile-time programming.
- C interoperability.
- Cross-compilation.
- Build configuration.
- Standard-library usage.
- Debug and release builds.
- Understanding Zig's interaction with the target system.
Chapter 4: Building the Development Workshop
- Installing the pinned Zig release.
- Configuring the project environment.
- Using Zig's build system.
- Debugging with GDB or LLDB.
- Using QEMU.
- Inspecting generated executables.
- Testing in virtual machines.
- Organizing reusable project components.
- Maintaining technical documentation.

Part II — Processes, Memory, and Execution
Chapter 5: Processes and Threads
- What a process is.
- Process creation.
- Process execution.
- Process termination.
- Process identifiers.
- Parent and child processes.
- Threads.
- Thread synchronization.
- Signals.
- Process scheduling concepts.
- Building a process-inspection utility.
Chapter 6: Virtual Memory
- Physical and virtual memory.
- Address spaces.
- Memory pages.
- Page permissions.
- Memory mapping.
- Stack and heap.
- Shared memory.
- Copy-on-write.
- Memory protection.
- Observing memory behavior.
- Building a memory inspection tool.
Chapter 7: Memory Allocators
- Why allocators exist.
- Allocation strategies.
- Free lists.
- Pools and arenas.
- Slab-style allocation.
- Fragmentation.
- Alignment.
- Allocation performance.
- Thread-aware allocation.
- Building a reusable allocator in Zig.
- Testing and benchmarking allocators.
Chapter 8: Executable Loading
- What happens when a program starts.
- ELF loading.
- Program headers.
- Memory mappings.
- Entry points.
- Dynamic linking.
- Process initialization.
- Environment and auxiliary vectors.
- Building a restricted educational executable loader.
- Understanding why a production loader is considerably more complex.
Chapter 9: Dynamic Linking and Runtime Behavior
- Shared libraries.
- Symbol resolution.
- Relocations.
- Dynamic loaders.
- Library search paths.
- ABI compatibility.
- Runtime initialization.
- Constructors and destructors.
- Building and loading shared libraries.
- Inspecting runtime dependencies.

Part III — Operating-System Components
Chapter 10: Files and Filesystems
- Files and directories.
- File descriptors.
- File metadata.
- Permissions.
- Directory traversal.
- Filesystem interfaces.
- Mounting.
- Virtual filesystems.
- Building filesystem utilities.
- Creating a simple filesystem image parser.
Chapter 11: Storage and Block Devices
- Storage device fundamentals.
- Block devices.
- Sectors and blocks.
- MBR.
- GPT.
- Partition tables.
- Disk images.
- Filesystem image creation.
- Direct block-device access.
- Building a disk-image inspection utility.
Chapter 12: Device Interfaces
- How userspace interacts with devices.
- Device nodes.
- /dev.
- /sys.
- udev.
- Device discovery.
- Device permissions.
- Hardware information.
- Building a device inspection utility.
Chapter 13: Networking
- Network interfaces.
- Sockets.
- TCP and UDP.
- Addressing.
- DNS.
- Client-server communication.
- Nonblocking I/O.
- Polling and event loops.
- Network error handling.
- Building a network utility in Zig.
Chapter 14: Interprocess Communication
- Pipes.
- Named pipes.
- Unix domain sockets.
- Shared memory.
- Message queues.
- Signals.
- Synchronization.
- Choosing an IPC mechanism.
- Building cooperating processes.
Chapter 15: Services and Process Supervision
- Background processes.
- Daemons.
- Service lifecycle.
- Starting and stopping processes.
- Monitoring child processes.
- Restart policies.
- Logging.
- Configuration.
- Graceful shutdown.
- Building a small userspace process supervisor.
This should be an educational component, not an attempt to replace established service managers such as systemd or OpenRC.

Part IV — Boot, Hardware, and Bare Metal
Chapter 16: Understanding the Boot Process
- Power-on and processor initialization.
- BIOS boot.
- UEFI boot.
- Boot devices.
- Bootloaders.
- Kernel loading.
- Initial RAM filesystems.
- Transition to userspace.
- Examining boot processes with QEMU.
Chapter 17: Building a Bootloader
- Bootloader responsibilities.
- BIOS boot fundamentals.
- UEFI applications.
- Loading executable images.
- Memory maps.
- Passing boot information.
- Establishing execution environments.
- Transitioning into a kernel.
- Using Zig for the main implementation.
- Isolating any necessary assembly startup code.
Chapter 18: Interrupts and Exceptions
- What interrupts are.
- Processor exceptions.
- Interrupt descriptor tables.
- Interrupt handlers.
- Interrupt entry and exit.
- Context preservation.
- Interrupt controllers.
- Timer interrupts.
- Hardware interrupt handling.
- Testing with emulated hardware.
Chapter 19: Communicating with Hardware
- Memory-mapped I/O.
- Port-mapped I/O.
- Processor registers.
- PCI and PCIe fundamentals.
- Device discovery.
- DMA concepts.
- Hardware access restrictions.
- Understanding device documentation.
- Building small hardware-interaction examples.
Chapter 20: Embedded Systems
- What embedded systems are.
- Microcontrollers.
- Memory constraints.
- Startup code.
- Peripheral interfaces.
- Timers.
- GPIO.
- UART.
- SPI and I²C.
- Cross-compilation.
- Debugging embedded programs.
- Using Zig where supported by the target.

Part V — Building System Software
Chapter 21: Command-Line Utilities
- Unix utility philosophy.
- Standard input and output.
- Exit codes.
- Arguments and options.
- Pipes and redirection.
- Text processing.
- File processing.
- Error reporting.
- Building a small suite of Unix-style utilities in Zig.
Chapter 22: Shells and Command Interpreters
- What a shell does.
- Command parsing.
- Quoting and escaping.
- Environment variables.
- Process execution.
- Pipelines.
- Redirection.
- Job control concepts.
- Built-in commands.
- Building a small command interpreter.
Chapter 23: System Libraries, APIs, and ABIs
- What a system library provides.
- Public interfaces.
- ABI stability.
- C ABI.
- Calling conventions.
- Symbol visibility.
- Static and shared libraries.
- C interoperability from Zig.
- Versioning and compatibility.
- Building a reusable library.
Chapter 24: Runtimes
- What a runtime is.
- Startup and initialization.
- Memory management.
- Error handling.
- Thread support.
- Runtime services.
- Language runtimes.
- Static versus dynamic runtime components.
- Examining how applications depend on their runtime.
Chapter 25: Compilers and Toolchains
- Compiler architecture.
- Lexing and parsing.
- Intermediate representations.
- Code generation.
- Assemblers.
- Linkers.
- Object files.
- Cross-compilation.
- Toolchain components.
- Building a small compiler or language toolchain component.

Part VI — Security, Reliability, and Performance
Chapter 26: Systems Security
- Privilege boundaries.
- Least privilege.
- Input validation.
- Memory safety.
- Buffer overflows.
- Integer overflows.
- Race conditions.
- Resource exhaustion.
- Secure interfaces.
- Hardening systems utilities.
Chapter 27: Reliability and Failure Handling
- Failure modes.
- Error propagation.
- Resource cleanup.
- Partial operations.
- Recovery.
- Logging.
- Defensive programming.
- Testing failure conditions.
- Designing dependable system components.
Chapter 28: Performance and Data-Oriented Design
- Measuring performance.
- Profiling.
- Cache behavior.
- Memory locality.
- Allocation overhead.
- Data layout.
- Branch behavior.
- Data-oriented design.
- Benchmarking.
- Optimizing based on evidence rather than assumptions.
Chapter 29: Debugging Systems Software
- Debug symbols.
- GDB and LLDB.
- Core dumps.
- Tracing system calls.
- Memory inspection.
- Concurrency debugging.
- QEMU debugging.
- Hardware and emulator differences.
- Reproducing difficult failures.
Chapter 30: Documentation and Maintenance
- Writing technical documentation.
- API documentation.
- Man pages.
- Configuration documentation.
- Architecture decisions.
- Versioning.
- Compatibility.
- Testing and continuous integration.
- Maintaining long-lived system software.

Part VII — Practical Capstone Projects
Project 1: A Unix Utility Suite
Build several small utilities in Zig.

The project should cover:
- Argument parsing.
- File operations.
- Standard input and output.
- Error handling.
- System calls.
- Testing.
- Man pages.
Project 2: A Userspace Process Supervisor
Build a small service manager capable of:
- Starting processes.
- Monitoring them.
- Restarting failed processes.
- Managing shutdown.
- Recording logs.
- Loading configuration.
Project 3: A Filesystem Image Tool
Build a tool that can:
- Inspect disk images.
- Parse partition tables.
- Identify filesystem metadata.
- Display directory structures.
- Extract files from a supported simple format.
Project 4: A Restricted Executable Loader
Build an educational loader that can:
- Parse a restricted ELF subset.
- Validate required headers.
- Map supported segments.
- Apply a limited set of relocations.
- Establish an execution environment.
- Explain unsupported ELF features.
Project 5: A Bootable Bare-Metal Program
Build a bootable program that:
- Starts under QEMU.
- Uses a documented boot interface.
- Initializes a minimal execution environment.
- Writes output through an available device interface.
- Demonstrates basic processor and memory concepts.
Project 6: A Reusable Systems Component
Build a library or runtime component intended for reuse by other projects.

The project should cover:
- Public API design.
- ABI decisions.
- Memory ownership.
- Error handling.
- Testing.
- Documentation.
- Packaging.
- Compatibility considerations.

Appendices
- Zig systems programming reference for the pinned release.
- Linux system call reference.
- Process and thread reference.
- Virtual memory reference.
- ELF reference.
- C ABI and interoperability reference.
- x86-64 architecture reference.
- BIOS and UEFI reference.
- Hardware interface reference.
- QEMU setup and debugging.
- Filesystem and partition reference.
- Networking reference.
- Cross-compilation reference.
- Systems programming testing checklist.
- Project documentation template.
Expected Outcome
By the end of Book 3, readers should be able to design, build, debug, and maintain practical systems software using Zig.

They should understand:
- How applications interact with operating systems.
- How processes, threads, memory, and executable loading work.
- How storage, filesystems, and networking interfaces operate.
- How to build utilities, services, libraries, and runtimes.
- How bootloaders and bare-metal programs work.
- How software communicates with hardware.
- How to use C interoperability when necessary.
- Where assembly is genuinely required.
- How to test, secure, profile, and document systems software.
The central theme is that systems programming is not limited to writing kernels. It is the engineering of the software infrastructure that makes applications, operating systems, and hardware work together.
