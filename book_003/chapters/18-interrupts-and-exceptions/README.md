# Chapter 18 — Interrupts and Exceptions

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 17](../17-building-a-bootloader/README.md) (the loader and the disk layout; this chapter's kernel is booted by it), Book 1 [Chapter 22](../../../book_001/chapters/22-debugging/README.md) (debugging with gdb) and Book 2 [Chapter 9](../../../book_002/chapters/09-dynamic-analysis-with-gdb/README.md) (gdb in more depth). The processor privilege and fault ideas of Book 1, Chapter 27 (what the processor forbids) are the motivation.

**By the end of this chapter you can:**
- Explain what happens, instruction by instruction, when the processor takes an exception or an interrupt, and what it pushes on the stack.
- Build a GDT and an IDT in Zig, and write the interrupt entry and exit stubs, the one part that must be assembly, and say why.
- Handle a processor exception (divide error, page fault, general protection fault, invalid opcode) and read its error code.
- Preserve and modify the interrupted program's registers, and prove that everything else comes back unchanged.
- Remap and program the classic interrupt controller and timer and take hardware interrupts, with the end-of-interrupt rule.
- Debug a kernel's interrupt handling with gdb and with QEMU's own log of exceptions, and diagnose a broken entry stub.

Everything runs under QEMU (software emulation) on the bootloader of Chapter 17. Commands and numbers are checked by `make test` for Zig 0.17.1 and QEMU 10.2.1.

## 18.1 What the processor does

A program runs one instruction after another until something forces a different course: an instruction cannot be completed (**exception**: divide by zero, a missing page, an instruction that does not exist), a program asks for it (**software interrupt**: `int3`, `int 0x80`), or a device wants attention (**hardware interrupt**: the timer, the keyboard). All three are handled by the same mechanism. The processor:

1. finds the **vector**, a number from 0 to 255 (the exception's own number, the operand of `int n`, or the number the interrupt controller supplies);
2. looks it up in the **interrupt descriptor table** (IDT), whose address is in the `IDTR` register, to get a **gate descriptor**: the address of the handler and a few attributes;
3. **pushes** the state it needs to resume: the stack pointer and segment, the flags, the code segment and the instruction pointer, and for some exceptions an **error code**;
4. clears the interrupt flag (for an "interrupt gate"), and jumps to the handler.

```text
   event                 vector              IDT (IDTR points at it)              handler
 +---------------+      +--------+      +-----------------------------+      +--------------------+
 | div by zero   | ---> |   0    | ---> | [0]  gate: handler, selector| ---> | stub -> dispatch   |
 | int3          | ---> |   3    | ---> | [3]  ...                    | ---> | stub -> dispatch   |
 | page fault    | ---> |  14    | ---> | [14] ...                    | ---> | stub -> dispatch   |
 | timer (IRQ 0) | ---> |  32    | ---> | [32] ...                    | ---> | stub -> dispatch   |
 +---------------+      +--------+      +-----------------------------+      +--------------------+
   exception, int n,     0..255          256 gates x 16 bytes                   ends with iretq
   or the controller
```

The handler ends with `iretq`, which pops those five values and resumes. That is all the hardware does. It does **not** save the general-purpose registers: that is software's job, and it is why the entry stub below must be assembly.

```text
 the stack when the handler starts (64-bit mode; the stack pointer goes DOWN, so low addresses are on top)

    higher addresses
    +----------------------+
    | SS                   |  +40      pushed by the processor,
    | RSP                  |  +32      always in 64-bit mode (even when the privilege level
    | RFLAGS               |  +24      does not change: the Intel manual's Figure 7-9)
    | CS                   |  +16
    | RIP                  |  +8       the instruction to resume at (for a fault: the one that failed)
    | error code (maybe)   |  +0       for some exceptions only (table below)
    +----------------------+  <-- rsp when the handler's first instruction runs
    lower addresses
```

> **Look it up.** Intel SDM Volume 3, chapter 7 ("Interrupt and Exception Handling"). In the edition cached in the repository ([the PDF](../../../reference/manuals/vendor/intel-sdm.pdf)): Table 7-1 (the vectors, page 3352), Figure 7-8 (the 64-bit gate descriptor, page 3371) and Figure 7-9 (the stack after an interrupt, page 3373); chapter and figure numbers move between editions of the manual, so search by title.

Which exceptions push an error code? Table 7-1 says: vectors 8 (double fault), 10 (invalid TSS), 11 (segment not present), 12 (stack fault), 13 (general protection fault), 14 (page fault), 17 (alignment check) and 21 (control protection). The others push nothing: a stub has to push a placeholder so every handler sees the same layout (§18.3). The kernel's own list is in `isr.zig`; the documentation exercise checks it against the manual.

## 18.2 The tables a kernel installs

**The GDT.** In 64-bit mode segmentation is almost gone (base and limit are ignored), but a code-segment descriptor must still exist, and `CS` must select it. The loader's GDT (Chapter 17) is in memory that the kernel is allowed to reuse, so the kernel's first act is to install its own:

<!-- listing: kernel/gdt.zig:6-20 -->
```zig
pub const code_selector: u16 = 0x08;
pub const data_selector: u16 = 0x10;

var table = [3]u64{
    0, // null
    0x00AF9A000000FFFF, // 0x08: 64-bit code, ring 0
    0x00CF92000000FFFF, // 0x10: data, ring 0
};
var pointer: cpu.TablePointer = undefined;

pub fn init() void {
    pointer = .{ .limit = @sizeOf(@TypeOf(table)) - 1, .base = @intFromPtr(&table) };
    cpu.lgdt(&pointer);
    cpu.reloadSegments(code_selector, data_selector);
}
```

Three 8-byte descriptors: null, 64-bit ring-0 code (`0x00AF9A000000FFFF`: access byte `9A` = present, code, readable; flags `A` = the **L** bit, "this is 64-bit code") and data. `reloadSegments` (in `cpu.zig`) changes `CS` with a far return, the only way to change it in 64-bit mode, and reloads the data segment registers.

**The IDT.** The table is 256 gate descriptors of 16 bytes. A Zig `packed struct(u128)` describes one exactly:

<!-- listing: kernel/idt.zig:6-39 -->
```zig
/// One 64-bit interrupt gate (Intel SDM Vol. 3, Figure 7-8).
pub const Gate = packed struct(u128) {
    offset_low: u16 = 0,
    selector: u16 = 0,
    ist: u3 = 0, // 0: stay on the current stack
    _zero1: u5 = 0,
    kind: u4 = 0, // 0xE: interrupt gate (clears IF on entry); 0xF: trap gate
    _zero2: u1 = 0,
    dpl: u2 = 0, // who may use `int n`: 0 = only ring 0
    present: bool = false,
    offset_mid: u16 = 0,
    offset_high: u32 = 0,
    _reserved: u32 = 0,

    pub fn interrupt(handler: usize) Gate {
        return .{
            .offset_low = @truncate(handler),
            .selector = gdt.code_selector,
            .kind = 0xE,
            .present = true,
            .offset_mid = @truncate(handler >> 16),
            .offset_high = @truncate(handler >> 32),
        };
    }
};

var table: [256]Gate = @splat(.{});
var pointer: cpu.TablePointer = undefined;

pub fn init() void {
    for (isr.stubs, 0..) |stub, v| table[v] = Gate.interrupt(@intFromPtr(stub));
    pointer = .{ .limit = @sizeOf(@TypeOf(table)) - 1, .base = @intFromPtr(&table) };
    cpu.lidt(&pointer);
}
```

```text
 one 64-bit interrupt gate, 16 bytes (Intel SDM Figure 7-8)

 byte 15..12      11..8              7..6        5          4            3..2        1..0
 +--------------+------------------+-----------+----------+------------+-----------+-----------+
 | (reserved)   | handler 63..32   | handler   | P DPL 0  | 0 0 0 IST  | selector  | handler   |
 |              |                  | 31..16    | type=0xE |            | = CS 0x08 | 15..0     |
 +--------------+------------------+-----------+----------+------------+-----------+-----------+
 type 0xE: interrupt gate (the processor clears IF on entry);  0xF: trap gate (IF unchanged)
 DPL: who may invoke the gate with `int n`;  IST: 0 = stay on the current stack
```

`Gate.interrupt(handler)` splits the handler's address into its three pieces, sets the selector to the kernel's code segment and the type to `0xE`. `idt.init` fills the first 48 entries with the stubs of §18.3 and executes `lidt`.

## 18.3 Entry and exit: the one part that must be assembly

When the processor delivers an interrupt, every general-purpose register still holds the interrupted program's values. A Zig function would use some of them without asking. So before any compiled code runs, an assembly stub must save them, and it must restore them just before `iretq`. Zig supports this directly: **`callconv(.naked)`** tells the compiler to emit no prologue, no epilogue, no return: the function body is exactly the assembly given.

There are 48 tiny stubs (one per vector) and one common routine. A stub's only job is to make the stack look the same for every vector:

<!-- listing: kernel/isr.zig:43-68 -->
```zig
/// Which exceptions push an error code. Intel's Table 7-1 lists 8, 10, 11, 12, 13, 14, 17 and 21; vectors 29 (#VC) and 30 (#SX)
/// are AMD's (they push one too), so this kernel lists them as well.
fn pushesErrorCode(v: u8) bool {
    return switch (v) {
        8, 10, 11, 12, 13, 14, 17, 21, 29, 30 => true,
        else => false,
    };
}

fn makeStub(comptime v: u8) *const fn () callconv(.naked) void {
    return &struct {
        fn stub() callconv(.naked) void {
            asm volatile (std.fmt.comptimePrint(
                    \\ {s}
                    \\ pushq ${d}
                    \\ jmp isr_common
                , .{ if (pushesErrorCode(v)) "" else "pushq $0", v }));
        }
    }.stub;
}

pub const stubs = blk: {
    var t: [vectors]*const fn () callconv(.naked) void = undefined;
    for (&t, 0..) |*slot, i| slot.* = makeStub(@intCast(i));
    break :blk t;
};
```

For a vector that pushes no error code, the stub pushes a zero; then it pushes its own vector number and jumps to the common routine (`makeStub` runs at compile time: the 48 functions are generated, not typed). The common routine saves everything, calls Zig with a pointer to the saved registers, restores, drops the two extra words and returns:

<!-- listing: kernel/isr.zig:70-110 -->
```zig
/// The code every stub jumps to: save everything, call the Zig dispatcher with a pointer to the saved registers, restore, return.
export fn isr_common() callconv(.naked) void {
    asm volatile (
        \\ pushq %%rax
        \\ pushq %%rbx
        \\ pushq %%rcx
        \\ pushq %%rdx
        \\ pushq %%rsi
        \\ pushq %%rdi
        \\ pushq %%rbp
        \\ pushq %%r8
        \\ pushq %%r9
        \\ pushq %%r10
        \\ pushq %%r11
        \\ pushq %%r12
        \\ pushq %%r13
        \\ pushq %%r14
        \\ pushq %%r15
        \\ movq %%rsp, %%rdi
        \\ cld
        \\ call dispatch
        \\ popq %%r15
        \\ popq %%r14
        \\ popq %%r13
        \\ popq %%r12
        \\ popq %%r11
        \\ popq %%r10
        \\ popq %%r9
        \\ popq %%r8
        \\ popq %%rbp
        \\ popq %%rdi
        \\ popq %%rsi
        \\ popq %%rdx
        \\ popq %%rcx
        \\ popq %%rbx
        \\ popq %%rax
    ++ (if (config.forget_addrsp) "" else "\n addq $16, %%rsp") ++
        \\
        \\ iretq
    );
}
```

The `Frame` structure is exactly the stack at the call, lowest address first:

```text
 stack when dispatch(frame) is called           Frame (kernel/isr.zig), 22 words = 176 bytes

   rsp -> +-------------------+  frame+0         r15
          | r15 ... r8 rbp    |                  r14 ... r8, rbp, rdi, rsi, rdx, rcx, rbx
          | rdi rsi rdx rcx   |
          | rbx rax           |  frame+112       rax        (15 pushes by isr_common, rax first)
          +-------------------+  frame+120       vector     (pushed by the per-vector stub)
          | vector            |  frame+128       error_code (the processor's, or the stub's 0)
          | error_code        |  frame+136       rip        (from here on: pushed by the processor)
          +-------------------+                  cs
          | rip cs rflags     |                  rflags
          | rsp ss            |                  rsp
          +-------------------+                  ss
```

<!-- expect: grep -c 'pushq %%r' kernel/isr.zig => 15 -->
The two assertions at the top of `isr.zig` pin the size (22 × 8 bytes) and the offset of `rip`. The arithmetic of **stack alignment** is why `call dispatch` is safe: the processor aligns the stack to 16 bytes before pushing its five words (40 bytes), the stub pushes two more (16), `isr_common` fifteen (120): 40 + 16 + 120 = 176 = 11 × 16, so the stack is again 16-byte aligned at the `call`, which is what the System V ABI requires. (A handler that used SSE would need that, and this kernel has no SSE at all, so a misalignment would stay hidden: the arithmetic is worth doing anyway.)

Everything on `iretq`'s return path is symmetrical: pop the 15 registers in reverse order, `addq $16, %rsp` to drop the vector and the error code, and `iretq` (which pops `rip`, `cs`, `rflags`, `rsp`, `ss`).

**Why assembly, in one sentence.** A register can only be saved before something overwrites it, and in a compiled function everything is overwritten before the first line of its body; `iretq` has no Zig spelling at all.

## 18.4 The Zig side

`dispatch` is the first Zig code that runs for an interrupt. It is five lines: look up the handler for the vector and call it with the saved registers.

<!-- listing: kernel/isr.zig:111-118 -->
```zig

var handlers: [vectors]?Handler = @splat(null);

pub fn register(vector: u8, h: Handler) void {
    handlers[vector] = h;
}

/// Called from isr_common with the saved registers. A handler may change the frame: `iretq` returns with those values.
```

A handler gets a **pointer to the saved frame**: whatever it changes comes back to the interrupted program when `iretq` pops the registers. That is the lever for everything that follows: a handler can decide where the program resumes (`frame.rip`), what a register contains, or whether it resumes at all.

## 18.5 Lab: a breakpoint and a register that changes

`int3` is the one-byte breakpoint instruction. Its handler (vector 3) writes `0x42` into the **saved** `rax` and returns. The test program sets `rbx` and `r12` to known values before the `int3` and reads all three afterwards:

<!-- listing: kernel/main.zig:87-106 -->
```zig

fn scenarioInt3() void {
    var a: u64 = 0;
    var b: u64 = 0;
    var c: u64 = 0;
    asm volatile (
        \\ movq $0x1111, %%rbx
        \\ movq $0x2222, %%r12
        \\ xorl %%eax, %%eax
        \\ int3
        \\ movq %%rax, %[a]
        \\ movq %%rbx, %[b]
        \\ movq %%r12, %[c]
        : [a] "=m" (a),
          [b] "=m" (b),
          [c] "=m" (c),
        :
        : .{ .rax = true, .rbx = true, .r12 = true, .memory = true });
    serial.print("after the breakpoint: rax={x} rbx={x} r12={x}\n", .{ a, b, c });
    serial.qemuExit(if (a == 0x42 and b == 0x1111 and c == 0x2222) exit_ok else exit_bad);
```

<!-- run: python3 -I scenario.py int3 -->
```console
$ python3 -I scenario.py int3
kernel: GDT and IDT loaded
kernel: scenario int3
exception 3 (breakpoint) rip=100f04; setting the saved rax to 0x42
after the breakpoint: rax=42 rbx=1111 r12=2222
[guest exit code 16]
```

Two things are shown. The handler's `rax` write arrived in the program (`rax=42`): the saved frame **is** the program's register file for the duration of the interrupt. And `rbx` and `r12`, which the handler's Zig code is free to use however it likes (they are callee-saved in the ABI, but the *stub* saves everything, not only the ones a C compiler would), came back unchanged: **context preservation** works. The exit code 16 is the kernel's own "the check passed" (§17.7).

`rip=` in the handler's message is the instruction *after* the `int3`: breakpoint is a **trap**, which resumes after the instruction, unlike the faults of the next section, which resume at the instruction that failed.

## 18.6 Lab: faults

Four scenarios provoke one fault each. Each handler prints what the processor saved and ends the run (a real kernel would kill the process or panic). `--symbolize` turns the raw address into `function+offset` using the kernel's symbol table, because a hexadecimal address means nothing to a reader and a function name does.

<!-- run: python3 -I scenario.py --symbolize div0 -->
```console
$ python3 -I scenario.py --symbolize div0
kernel: GDT and IDT loaded
kernel: scenario div0
exception 0 (divide error) error=0 rip=trigger_div0+13 cs=8
[guest exit code 16]
```

**Divide error (vector 0).** `rip` is `trigger_div0+13`: the address of the `divl %ecx` itself, not the instruction after it. A fault is reported *at* the instruction that failed so that, after the handler has repaired the cause, the instruction can run again. Here nothing can repair a zero divisor: the handler ends the run.

<!-- run: python3 -I scenario.py --symbolize pf -->
```console
$ python3 -I scenario.py --symbolize pf
kernel: GDT and IDT loaded
kernel: scenario pf
exception 14 (page fault) error=0 rip=trigger_pf+4 cs=8
  cr2=40000000
[guest exit code 16]
```

**Page fault (vector 14).** The load from `0x40000000` is the first byte above the 1 GiB the loader mapped, so the processor found no page. The faulting *address* is not in the stack frame: it is in the control register `CR2`, which the handler reads (`cpu.readCr2()`). The error code tells *why*: here `0`, meaning "page not present, read, supervisor mode". The bits (Intel SDM Figure 7-11, page 3399 of the cached PDF): bit 0 is 1 for a protection violation and 0 for a missing page; bit 1 is 1 for a write; bit 2 is 1 for a user-mode access; bit 4 is 1 for an instruction fetch. Exercise 2 provokes a write and gets `2`.

<!-- run: python3 -I scenario.py --symbolize gp -->
```console
$ python3 -I scenario.py --symbolize gp
kernel: GDT and IDT loaded
kernel: scenario gp
exception 13 (general protection fault) error=1234 rip=trigger_gp+8 cs=8
[guest exit code 16]
```

**General protection fault (vector 13).** The program loads the nonsense value `0x1234` into the `DS` segment register. The error code is the **selector** that caused the fault, with a few flag bits (SDM Figure 7-7): `0x1234`, the value we loaded. Many different mistakes raise #GP; the error code, and `rip`, are how you tell them apart.

<!-- run: python3 -I scenario.py --symbolize ud -->
```console
$ python3 -I scenario.py --symbolize ud
kernel: GDT and IDT loaded
kernel: scenario ud
exception 6 (invalid opcode) error=0 rip=trigger_ud+4 cs=8
[guest exit code 16]
```

**Invalid opcode (vector 6).** `ud2` is the instruction defined to be undefined (Zig's `@trap()` compiles to it on x86). No error code (a zero from the stub). Code that jumps into data usually ends here.

<!-- expect: python3 -I scenario.py --symbolize gp => error=1234 -->
The error values `0`, `0`, `1234` and `0` above are in this order for the vectors 0, 14, 13 and 6, and `1234` is the only non-zero one: it is a hexadecimal selector, not a count.

## 18.7 Hardware interrupts: the controller and the timer

Exceptions come from the processor; **hardware interrupts** come from devices, through an **interrupt controller**. The PC's classic one is a pair of 8259 chips (the "PIC", eight lines each, the second chained to line 2 of the first) and QEMU emulates it. Programming it is writing a fixed sequence of "initialization command words" to four I/O ports (`kernel/pic.zig`). Its main job is to **remap**: by default IRQ 0 to 7 arrive as vectors 8 to 15, which collide with the processor's own exception vectors, so the kernel moves them to 32 to 47.

<!-- listing: kernel/pic.zig:12-37 -->
```zig
pub fn init(mask1: u8, mask2: u8) void {
    cpu.outb(pic1_cmd, 0x11); // ICW1: initialize, expect ICW4
    cpu.outb(pic2_cmd, 0x11);
    cpu.outb(pic1_data, first_vector); // ICW2: vector offsets
    cpu.outb(pic2_data, first_vector + 8);
    cpu.outb(pic1_data, 4); // ICW3: the second controller hangs off IRQ 2
    cpu.outb(pic2_data, 2);
    cpu.outb(pic1_data, 0x01); // ICW4: 8086 mode
    cpu.outb(pic2_data, 0x01);
    cpu.outb(pic1_data, mask1); // a 1 bit masks (blocks) that IRQ
    cpu.outb(pic2_data, mask2);
}

/// End of interrupt: without it the controller delivers no further interrupt of this or lower priority.
pub fn eoi(irq: u8) void {
    if (irq >= 8) cpu.outb(pic2_cmd, 0x20);
    cpu.outb(pic1_cmd, 0x20);
}

/// Program timer channel 0 to fire `hz` times a second (its input clock is 1,193,182 Hz).
pub fn startTimer(hz: u32) void {
    const divisor: u16 = @intCast(1193182 / hz);
    cpu.outb(0x43, 0x34); // channel 0, low then high byte, mode 2 (rate generator)
    cpu.outb(0x40, @truncate(divisor));
    cpu.outb(0x40, @truncate(divisor >> 8));
}
```

```text
   devices            interrupt controllers (8259 pair)                 processor
 +---------+  IRQ0   +--------------------------+
 | timer   | ------> | master PIC   IRQ0..IRQ7  | -- INT: vector = 32 + IRQ --->  IDT[32..39]
 | keyboard| ------> |   (IRQ1 = keyboard)      |
 +---------+  IRQ1   |   IRQ2 <---- slave PIC   |
                     +--------------------------+       IF flag must be 1, and the line
                     | slave PIC    IRQ8..IRQ15 | ------> unmasked, or the request waits
                     +--------------------------+  vector = 40 + (IRQ - 8) -> IDT[40..47]
          the handler ends by writing EOI (0x20) to the controller that raised the request
```

Three rules of hardware interrupts that exceptions do not have:

- **Masking.** The second argument of `init` is the mask: a 1 bit blocks that line. The timer test unmasks only IRQ 0 (mask `0xFE`).
- **End of interrupt.** The controller delivers no more interrupts of this priority until the handler writes the **EOI** command to it. Forgetting it is the classic bug: one tick, then silence.
- **The interrupt flag.** The processor takes hardware interrupts only when `IF` is 1. An interrupt gate clears it on entry (so handlers are not interrupted by default); `sti` sets it.

The timer is the 8254 chip: a 1,193,182 Hz clock and a 16-bit divisor. `startTimer(100)` programs a divisor of 11,931:

<!-- expect: python3 -c "print(1193182 // 100)" => 11931 -->
<!-- expect: python3 -c "print(round(1193182 / (1193182 // 100), 4))" => 100.0069 -->
11931 gives `100.0069` ticks a second (not exactly 100: the divisor is an integer).

The kernel waits for five ticks:

<!-- listing: kernel/main.zig:107-114 -->
```zig
}

fn scenarioTimer() void {
    pic.init(0xFE, 0xFF); // only IRQ 0 (the timer) is allowed through
    pic.startTimer(100);
    while (ticks < 5) cpu.waitForInterrupt();
    cpu.cli();
    serial.print("timer: {d} ticks counted by the interrupt handler\n", .{ticks});
```

`cpu.waitForInterrupt()` is `sti; hlt` as a *single* inline-assembly statement, and the reason is a race: `sti` takes effect after the **next** instruction, so an interrupt cannot arrive between the two, and `hlt` then sleeps until it does. Written as two separate calls, the compiler could place other instructions between them, an interrupt could arrive after `sti` and before `hlt`, its handler would run, and `hlt` would then sleep with nothing left to wake it. (Exercise 5 checks the generated code.)

<!-- run: python3 -I scenario.py timer -->
```console
$ python3 -I scenario.py timer
kernel: GDT and IDT loaded
kernel: scenario timer
timer: 5 ticks counted by the interrupt handler
[guest exit code 16]
```

The program counts five ticks in the handler (`onTimer`: increment, then EOI) and prints. The test does not time anything: how long five ticks took depends on the machine, and a test that depends on speed is a test that fails on a loaded computer. It checks only that five interrupts were delivered and counted.

## 18.8 Debugging an interrupt: gdb and the emulator's log

**gdb.** The kernel under QEMU can be frozen before its first instruction and examined (`-S -gdb tcp::PORT`, as in Chapter 17). A hardware breakpoint in `dispatch` stops the machine when the first exception arrives:

<!-- run: python3 -I gdb_session.py out/disk.img "scenario=div0" dispatch.gdb 19631 2>&1 | grep -v '^warning' -->
```console
$ python3 -I gdb_session.py out/disk.img "scenario=div0" dispatch.gdb 19631 2>&1 | grep -v '^warning'
0x000000000000fff0 in ?? ()
Hardware assisted breakpoint 1 at 0x102390: file isr.zig, line 120.

Breakpoint 1, isr.dispatch (frame=0x1ea10) at isr.zig:120
120	    if (handlers[@intCast(frame.vector)]) |h| h(frame);
#0  isr.dispatch (frame=0x1ea10) at isr.zig:120
#1  0x0000000000102370 in isr.isr_common () at isr.zig:72
$1 = 0
$2 = 0x0
$3 = 0x100e1d
trigger_div0 + 13 in section .text
   0x100e1d <main.trigger_div0+13>:	div    %ecx
   0x100e1f <main.trigger_div0+15>:	pop    %rbp
$4 = 0x8
$5 = 0x10046
[Inferior 1 (process 1) detached]
```

(The script asks for `bt 2`: gdb cannot unwind past the naked stub, which has no unwind information, so a full `bt` continues with stack words reinterpreted as return addresses. The honest summary: gdb sees *two* frames, `dispatch` and `isr_common`, and the interrupted program's own place is found by reading `frame.rip`, as the last lines do.)

The values are the saved frame: vector 0, error code 0, `rip` in `trigger_div0` at the `div` instruction (gdb shows it: `x/2i`), `cs` = 8 (our code selector) and `rflags` `0x10046`, where bit 1 is the always-one bit, bit 2 the parity flag, bit 6 the zero flag (the `xor` before the `div`) and bit 16 the **resume flag (RF)**, which the processor sets in the saved flags when it delivers a fault, so that the retried instruction does not immediately trigger the same instruction breakpoint again. The dispatcher is seen *during* the exception: the program is mid-instruction-stream, interrupted, with its registers parked in a structure.

**The emulator's log.** `qemu -d int -D FILE` records every exception and interrupt the *emulated processor* takes, from the outside, with the vector, the error code and where: no breakpoint, no kernel cooperation. `scenario.py --int-log` shows the interesting records:

<!-- run: python3 -I scenario.py --int-log int3 -->
```console
$ python3 -I scenario.py --int-log int3
v=03 e=0000 int at main.scenarioInt3+51
[guest exit code 16]
```

One event: vector 3 (`v=03`), a software interrupt (`int`), inside the scenario function. A healthy kernel produces a short log; a sick one produces a pattern, as the next section shows.

## 18.9 When the stub is wrong

Entry and exit code is where a small mistake does the most damage, because nothing exists below it to report the error. `zig build -Dforget_addrsp` builds a kernel whose `isr_common` omits one instruction: the `addq $16, %rsp` that drops the vector and the error code before `iretq`. (The `Makefile` builds it as `out/broken.img`.) Run the breakpoint scenario on it:

<!-- run: python3 -I scenario.py --disk out/broken.img --elf out/broken/bin/kernel --symbolize int3 -->
```console
$ python3 -I scenario.py --disk out/broken.img --elf out/broken/bin/kernel --symbolize int3
kernel: GDT and IDT loaded
kernel: scenario int3
exception 3 (breakpoint) rip=main.scenarioInt3+52; setting the saved rax to 0x42
exception 13 (general protection fault) error=0 rip=isr.isr_common+55 cs=8
[guest exit code 124]
```

The first part is as before: the breakpoint handler ran and wrote `rax`. Then a **second exception**, vector 13, *inside the exit stub* (`isr_common+55` is the `iretq`). The guest exit code 124 is the handler's "this was not the exception I expected" (`0x7C`).

```text
 what iretq expects                         what the broken stub leaves (vector and error code not dropped)

 rsp -> +---------+                         rsp -> +---------+
        | rip     |  where to resume               | vector  |  3   <- popped as "rip": return to address 3
        | cs      |  0x08                          | error   |  0   <- popped as "cs":  the null selector
        | rflags  |                                | rip     |      <- popped as "rflags"
        | rsp     |                                | cs      |      <- popped as "rsp"
        | ss      |                                | rflags  |      <- popped as "ss"
        +---------+                                +---------+
```

What went wrong is visible from the stack picture of §18.3: without the `addq`, `iretq` pops the **vector number** (3) and the **error code** (0) as if they were `rip` and `cs`. It tries to return to address 3 with code segment 0: a null selector, and loading it is a general protection fault. The emulator's log shows the same story without any cooperation from the kernel:

<!-- run: python3 -I scenario.py --disk out/broken.img --elf out/broken/bin/kernel --int-log int3 -->
```console
$ python3 -I scenario.py --disk out/broken.img --elf out/broken/bin/kernel --int-log int3
v=03 e=0000 int at main.scenarioInt3+51
v=0d e=0000 fault at isr.isr_common+55
[guest exit code 124]
```

Read it as a diagnosis: a *fault* (`e=0000`) at `isr_common+55`, which is `iretq`: the instruction that returns from an exception is itself failing, which means the stack it pops is wrong. The method is general: **when a handler's exit faults, look at what the exit pops.** A worse variant of this bug has no second exception to see: the machine returns to garbage and executes it. The first two things to check in an unexplained crash after an interrupt are the stub's balance of pushes and pops, and whether the stack was aligned.

## 18.10 Testing with emulated hardware

An emulator is a test bench that cannot be had with real hardware: it can *press a key* on demand. QEMU's **monitor** is a text console, here on a TCP port, whose `sendkey` command injects a key press and release into the emulated PS/2 keyboard. The keyboard raises IRQ 1, and the handler reads one **scancode** byte from I/O port `0x60` per event. The independent challenge (§18.12) builds that kernel; its test (`keys.py`) waits until the kernel prints `keys: ready`, sends `sendkey a`, and expects two scancodes: `0x1e` (the key `a` pressed) and `0x9e` (released: the same code with the high bit set).

This pattern, **drive the hardware model from the test**, is what makes interrupt code testable at all. The tests in this chapter take no wall-clock time for granted: they wait for a *line of output*, never for a number of seconds.

## 18.11 What this kernel does not do

- **No TSS and no IST.** A fault on a bad stack (for example a stack overflow into unmapped memory) causes a *second* fault while the processor tries to push the frame: a **double fault**, and if that fails too, a **triple fault**, which resets the machine. A real kernel gives vector 8 its own stack through the TSS's interrupt stack table (Intel SDM section 7.14.5). Here the double-fault handler is the default one, so a double fault would print "unexpected interrupt 8" only if the stack still works.
- **The legacy PIC, not the APIC.** Modern machines use the local and I/O APICs, which route interrupts to many processors and are programmed through memory-mapped registers (Chapter 19 covers that kind of access); the 8259 is still emulated for compatibility, which is why this chapter can use it.
- **One processor, one stack.** The kernel keeps the loader's stack (`rsp` at 0x1F000 on entry) and nothing guards it.
- **Handlers do not nest or schedule.** There is no mechanism for an interrupt to change which code runs: no scheduler, no deferred work.
- **Only ring 0.** There is no user mode, so no stack switch on interrupt, and `DPL` of every gate is 0.
- **A fault is never repaired.** A real page-fault handler maps a page and returns; here the scenarios end the run, except Exercise 3, which steps over an instruction.

## 18.12 Guided exercises

Solutions are in [`exercises/solutions/ch18`](../../exercises/solutions/ch18/); `check_ch18.py` re-runs each one. The two extra kernels are built with `zig build -Dkernel=PATH --prefix DIR`.

**Exercise 1: read a gate from the debugger.** Start the kernel under gdb, stop at the first exception, and read the IDT gate for vector 14 as two 64-bit words (`nm zig-out/bin/kernel | grep idt.table` gives the table's address). Decode the handler address, the selector and the type byte. What are the first two instructions at that address, and why does vector 14 differ from vector 0 there?

**Exercise 2: a write fault.** Provoke a page fault with a **write** to the same unmapped address. What is the error code now, and which bit of it says it was a write? Print the three bits `P`, `W/R` and `U/S` in words in the handler.

**Exercise 3: step over the instruction.** Change the divide-error handler so that, instead of ending the run, it moves the saved `rip` past the 2-byte `divl %ecx` and returns. The program should print that it survived. (Which register still contains what after the interrupted `div`?)

**Exercise 4: the tick rate.** The handler counts ticks. Compute, for the divisors the timer can use, the exact rate of `startTimer(100)`, `startTimer(1000)` and `startTimer(18)`, and say which one is not an integer number of ticks per second per tick. (No emulator needed.)

**Exercise 5: `sti; hlt`.** Disassemble the kernel and find the `sti`. Show that `hlt` is the very next instruction. Then explain in two sentences what could go wrong if they were separated.

## 18.13 Independent challenge, documentation exercise, broken program

**Challenge: the keyboard.** Write a kernel (scenario `keys`) that unmasks IRQ 1, handles it by reading port `0x60`, printing the scancode and sending EOI, and exits after two scancodes. Test it by pressing the key `a` through QEMU's monitor (§18.10).

**Documentation exercise.** In the Intel SDM, find Table 7-1 (page 3352 and 3353 of the cached PDF) and list the vectors for which the *Error Code* column says Yes. Compare with `pushesErrorCode` in `kernel/isr.zig`. (Hint: the kernel's list has two more vectors than the manual's: find out which two, and in which other manual they are described.)

**Broken program.** §18.9's kernel is the broken program of this chapter. Find the bug from the symptom alone, using the emulator's log and gdb, **without reading the diff**: which instruction is missing, and what would a *second* missing instruction (`cld`) do to a handler that copies memory? The diagnosis is in [`exercises/solutions/ch18/broken-answer.md`](../../exercises/solutions/ch18/broken-answer.md).

## 18.14 Summary

- An interrupt is the processor looking up a vector in the IDT, pushing five words (and sometimes an error code), and jumping; `iretq` undoes it. It saves no general register: an assembly stub must.
- The kernel's stubs are 48 generated `callconv(.naked)` functions and one common routine that saves the registers, calls a Zig dispatcher with a pointer to the saved frame, and restores. A handler changes the interrupted program by changing that frame.
- Faults report the instruction that failed; traps the one after it. A page fault's address is in `CR2`, its reason in the error code.
- Hardware interrupts need an interrupt controller (remapped away from the exception vectors), the interrupt flag, and an end-of-interrupt write; `sti; hlt` must be one unit.
- An emulator can both inject hardware events (`sendkey`) and report every exception it delivers (`-d int`): both are the test tools for this code, and tests wait for output, never for time.

## 18.15 What to carry forward

- `kernel/{gdt,idt,isr,pic,cpu}.zig` are the interrupt layer for the later chapters of Part IV; Chapter 19 adds device access (memory-mapped and port-mapped I/O, PCI) on top of the same kernel.
- **Zig 0.17.1 facts recorded here:** `callconv(.naked)` functions may contain only inline assembly (a comptime-built string with `std.fmt.comptimePrint` is allowed); clobbers are a struct literal (`.{ .rax = true, .memory = true }`); `@call(.never_inline, f, .{})` keeps a function from being inlined into its caller (needed so a fault report can name it); `packed struct(u128)` lays out fields from bit 0 (a gate); `@splat` replaces the `[_]u8{0} ** n` spelling; `export` does not prevent inlining.
