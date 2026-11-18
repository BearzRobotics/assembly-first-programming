# Chapter 12 — Device Interfaces

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 10](../10-files-and-filesystems/README.md) (the system-call layer, `statx`, permissions), [Chapter 11](../11-storage-and-block-devices/README.md) (block devices, their numbers and sizes) and [Book 1, Chapter 21](../../../book_001/chapters/21-files/README.md) (`open`, `read`, `write` from assembly). Tools: `lsblk` and `udevadm` (Ubuntu packages `util-linux` and `udev`, installed by default) are used to *check* the programs, never to build them.

**By the end of this chapter you can:**
- Explain what a device node is, what its major and minor numbers select, and why a node's existence says nothing about whether the hardware is present.
- Say what `/dev/null`, `/dev/zero`, `/dev/full` and `/dev/urandom` do through `read` and `write`, and write a program that reports a failed write the way it should.
- Open a pseudo-terminal, use `ioctl` on it, and show the line discipline between its two ends.
- Read `/sys` and `/proc` to discover devices, and build `sysview`, a device inspection utility whose output you can compare with `lsblk`.
- Say what udev adds to what the kernel knows, and say who may open a node and why the simple rule and the kernel's answer can differ.

Chapter 10 made files the interface to storage. Linux uses the same interface for almost everything else: terminals, random numbers, sound cards, GPUs, the CPU's own description of itself. The reason is old and practical: `open`, `read`, `write`, `ioctl` and `close` are enough to talk to any device, and the permission system that already protects files protects devices too. This chapter looks at the four places a program meets a device: the **device node** in `/dev`, the **`ioctl`** that carries what read and write cannot, the **`/sys`** tree where the kernel describes what it found, and the **permissions** that decide who may use it.

**A rule for this chapter.** The programs only read. They open device nodes that anyone may open (null, zero, full, urandom, a pseudo-terminal) and read files in `/sys` and `/proc`. Nothing here writes to a real device, and `sysview` also runs against a fake `/sys` (a *fixture* directory) so that its output is the same on every machine.

## 12.1 What a device node is

A **device node** is a file with a special type: a **character device** (a stream of bytes: a terminal, a random-number generator) or a **block device** (an array of sectors, Chapter 11). It holds no data. It holds two numbers, the **major** and the **minor**, and when a program opens it, the kernel hands the request to the **driver** registered under that major number, which uses the minor number to pick the device.

```text
   program                  kernel
  +-----------+        +--------------------------------------+
  | open      |        | /dev/zero   c 1:5                    |
  | ("/dev/   | -----> |     |                                |
  |  zero")   |        |     v   major 1 = driver "mem"       |
  +-----------+        |   +----------------------+           |
                       |   | mem driver           | minor 5   |
                       |   | minor 3 null         | -------+  |
                       |   | minor 5 zero         |        |  |
                       |   | minor 7 full  ...    |        v  |
                       |   +----------------------+  reads return zeros
                       +--------------------------------------+
```

`stat` shows the type and the numbers (the fields `rdev_major` and `rdev_minor` of `statx`). The directory `/dev` is a virtual file system (`devtmpfs`, section 10.6 of the previous chapter) that the kernel fills as drivers find devices; a user-space daemon, `udev`, then adjusts the names and permissions (section 12.8). Because the nodes are only names, a node can exist for hardware that is not there (the open fails with `ENODEV` or `ENXIO`), and the hardware can be present with no node (the driver is not loaded). `/proc/devices` lists the drivers that are registered, by major number.

`devnode` prints what a path is, or, with `--known`, checks the nodes whose numbers the kernel documents against this machine:

<!-- listing: src/devnode.zig:8-16 -->
```zig
const known = [_]Known{
    .{ .path = "/dev/null", .kind = 'c', .major = 1, .minor = 3, .what = "discards writes, reads end-of-file" },
    .{ .path = "/dev/zero", .kind = 'c', .major = 1, .minor = 5, .what = "reads zeros" },
    .{ .path = "/dev/full", .kind = 'c', .major = 1, .minor = 7, .what = "writes fail with ENOSPC" },
    .{ .path = "/dev/random", .kind = 'c', .major = 1, .minor = 8, .what = "random bytes" },
    .{ .path = "/dev/urandom", .kind = 'c', .major = 1, .minor = 9, .what = "random bytes" },
    .{ .path = "/dev/tty", .kind = 'c', .major = 5, .minor = 0, .what = "the controlling terminal of the process" },
    .{ .path = "/dev/ptmx", .kind = 'c', .major = 5, .minor = 2, .what = "opens a new pseudo-terminal master" },
};
```

<!-- run: ./zig-out/bin/devnode --known -->
```console
$ ./zig-out/bin/devnode --known
/dev/null      c 1:3  as documented  discards writes, reads end-of-file
/dev/zero      c 1:5  as documented  reads zeros
/dev/full      c 1:7  as documented  writes fail with ENOSPC
/dev/random    c 1:8  as documented  random bytes
/dev/urandom   c 1:9  as documented  random bytes
/dev/tty       c 5:0  as documented  the controlling terminal of the process
/dev/ptmx      c 5:2  as documented  opens a new pseudo-terminal master
```

Seven nodes, seven documented numbers, and every one of them is where the table says. The numbers are the kernel project's (`Documentation/admin-guide/devices.txt`), a few are allocated dynamically (NVMe's 259, Chapter 11), and the `mem` driver at major 1 is what `/proc/devices` calls it. On any other node `devnode` prints the type and numbers, here from this machine (not checked by the prose test, because they depend on the machine):

```console
$ ./zig-out/bin/devnode /dev/nvme0n1 /dev/kvm /dev/tty1
/dev/nvme0n1: b 259:0 mode 660 owner 0 group 6
/dev/kvm: c 10:232 mode 660 owner 0 group 993
/dev/tty1: c 4:1 mode 600 owner 0 group 5
```

## 12.2 Four character devices

The classic four are the smallest drivers in the kernel and the best illustration of what the `read` and `write` calls promise. `chardev` makes each of them do its trick:

<!-- listing: src/chardev.zig:13-54 -->
```zig
    // /dev/null
    {
        const fd = try sys.open("/dev/null", .{ .ACCMODE = .RDWR }, 0);
        defer sys.close(fd);
        var b: [64]u8 = undefined;
        var junk: [100]u8 = @splat(0x5a);
        const wrote = try sys.write(fd, &junk);
        const got = try sys.read(fd, &b);
        try out.print("/dev/null: write of 100 bytes returns {d}; read returns {d} (end of file)\n", .{ wrote, got });
        try out.print("/dev/null: lseek to 12345 returns {d}\n", .{try sys.lseek(fd, 12345, 0)});
    }
    // /dev/zero
    {
        const fd = try sys.open("/dev/zero", .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(fd);
        var b: [4096]u8 = undefined;
        @memset(&b, 0xff);
        const got = try sys.read(fd, &b);
        try out.print("/dev/zero: read of 4096 bytes returns {d}, all zero: {s}\n", .{ got, if (std.mem.allEqual(u8, b[0..got], 0)) "yes" else "no" });
    }
    // /dev/full
    {
        const fd = try sys.open("/dev/full", .{ .ACCMODE = .RDWR }, 0);
        defer sys.close(fd);
        if (sys.write(fd, "x")) |n| try out.print("/dev/full: write returned {d}\n", .{n}) else |e| try out.print("/dev/full: write fails with {s}\n", .{@errorName(e)});
        var b: [8]u8 = undefined;
        try out.print("/dev/full: read of 8 bytes returns {d} (it reads like /dev/zero)\n", .{try sys.read(fd, &b)});
    }
    // /dev/urandom and getrandom(2)
    {
        const fd = try sys.open("/dev/urandom", .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(fd);
        var a: [32]u8 = undefined;
        var b: [32]u8 = undefined;
        _ = try sys.read(fd, &a);
        _ = try sys.read(fd, &b);
        try out.print("/dev/urandom: two reads of 32 bytes differ: {s}\n", .{if (std.mem.eql(u8, &a, &b)) "no" else "yes"});
        var c: [32]u8 = undefined;
        const n = try sys.check(linux.getrandom(&c, c.len, 0));
        try out.print("getrandom(2): {d} bytes, no file descriptor needed\n", .{n});
    }
    // an ioctl that a character device does not understand
```

<!-- run: ./zig-out/bin/chardev -->
```console
$ ./zig-out/bin/chardev
/dev/null: write of 100 bytes returns 100; read returns 0 (end of file)
/dev/null: lseek to 12345 returns 0
/dev/zero: read of 4096 bytes returns 4096, all zero: yes
/dev/full: write fails with ENOSPC
/dev/full: read of 8 bytes returns 8 (it reads like /dev/zero)
/dev/urandom: two reads of 32 bytes differ: yes
getrandom(2): 32 bytes, no file descriptor needed
TIOCGWINSZ on /dev/null: ENOTTY (not a terminal)
```

Each line is a sentence of `null(4)`, `zero(4)` or `full(4)`:

- **`/dev/null`** swallows writes (`write` returns the full count) and reads end-of-file at once; `lseek` succeeds and returns 0. It is the right place to send output you do not want.
- **`/dev/zero`** reads as an endless stream of zero bytes (a private `mmap` of it gives zero-filled memory).
- **`/dev/full`** is the test tool of the exercises: any write fails with `ENOSPC`, "no space left on device", like a full disk, so that you can check what your program does when its output cannot be written.
- **`/dev/urandom`** returns random bytes from the kernel's generator and never blocks once the system has started. `getrandom(2)` is the same generator without a file descriptor, which matters in a process that has none to spare (a `chroot`, a sandbox).
- **An ioctl the device does not understand** fails with `ENOTTY`, the error whose name is a historical accident: "inappropriate ioctl for device".

## 12.3 `ioctl`, and a pseudo-terminal

`read` and `write` move bytes. Everything else a device can do (set the speed of a serial port, ask how many sectors a disk has, resize a terminal) goes through **`ioctl(fd, request, argument)`**. The request number is a 32-bit value built from four fields by the macros `_IO`, `_IOR`, `_IOW` and `_IOWR`: a direction (does the argument go in, out, or both), the size of the argument, a one-byte "type" that names the driver (`'T'` for terminals), and a sequence number:

```text
   31 30 | 29 ......... 16 | 15 ...... 8 | 7 ...... 0
   +-----+-----------------+-------------+-----------+
   | dir |  argument size  |  type byte  |  number   |      TIOCGPTN = _IOR('T', 0x30, unsigned int)
   +-----+-----------------+-------------+-----------+                = 0x80045430
   dir: 0 none, 1 write (argument goes in), 2 read (comes out)
```

So `0x80045430` is "read direction, a 4-byte argument, type `T` (0x54), number 0x30": the number of the pseudo-terminal slave. `ptydemo` uses a **pseudo-terminal**, the device pair behind every terminal emulator and every `ssh` session. Opening `/dev/ptmx` creates a **master**; `ioctl`s unlock it and say which `/dev/pts/N` is its **slave**; a program that opens the slave sees an ordinary terminal. Between the two ends sits the **line discipline**, kernel code that edits lines, echoes characters and turns `\n` into `\r\n`.

```text
   terminal emulator / sshd                                     the program in the terminal
          |                                                              |
     master fd  ----- writes go in ---+                       +---- slave fd (/dev/pts/N)
     (/dev/ptmx)                      v                       v
                              +---------------------------------+
                              |  line discipline: echo, \n->\r\n |
   reads come out  <----------|  line editing, signals (^C)      |------> reads come out
                              +---------------------------------+
```

<!-- run: ./zig-out/bin/ptydemo -->
```console
$ ./zig-out/bin/ptydemo
the slave is /dev/pts/N: a character device, major 136
window size set on the master, read on the slave: 24 rows x 80 columns
slave read 3 bytes: "hi\n"
master read 4 bytes of echo: hi\r\n
ECHO is on by default
with ECHO off the slave still reads 6 bytes, and the master has 0 bytes of echo waiting
```

Read the output against the diagram. The window size set on the master with `TIOCSWINSZ` is read back from the slave with `TIOCGWINSZ`: the size lives in the pair, which is how a terminal emulator tells `vi` that you resized the window. The master wrote `hi\n`; the slave **read** `hi\n` (3 bytes) and the master **also read the echo**, 4 bytes `hi\r\n`: the line discipline echoed the input and translated the newline, which is the terminal doing what a terminal does. Then the program turned `ECHO` off in the `termios` structure with `TCGETS` and `TCSETS`: the slave still read its 6 bytes, and the master had 0 bytes of echo waiting. That is exactly how `sudo` and `ssh` read a password without displaying it.

(The number of the slave, `/dev/pts/N`, is not printed: it depends on how many terminals are open on the machine. Its major, 136, is the pty slave driver, `pts` in `/proc/devices`.) The `termios` offsets are Linux-specific: `c_lflag` is the fourth 32-bit word of the structure `TCGETS` returns, on this kernel and architecture (x86-64); the C library's `termios` is a different, larger layout. This is the kind of detail a systems programmer must verify rather than assume, and the program says so in a comment.

## 12.4 `/sys`: the kernel describes what it found

Where `/dev` gives you *handles*, `/sys` gives you *descriptions*. The kernel keeps a tree of every device it knows (the **device model**) and shows it as a directory tree: each directory is a device, and each file is an **attribute** holding one value as text. There is no binary format to parse: `cat /sys/block/nvme0n1/size` prints a number.

```text
   /sys
   +-- block/                  one entry per block device (symbolic links into devices/)
   |   +-- vda/
   |       +-- dev              "252:0"          major:minor
   |       +-- size             "41943040"       in 512-byte sectors, whatever the sector size
   |       +-- ro, removable    "0"
   |       +-- queue/rotational "1"              1 = spinning disk
   |       +-- vda1/            a partition: its own dev, size, partition, start
   +-- class/                  devices grouped by kind: block/, net/, tty/ ...
   +-- devices/                the real hierarchy: pci0000:00/ ... (where the links lead)
```

Four rules make `/sys` easy to use. One value per file, as text. Numbers are decimal (or hexadecimal where the file says so). `size` counts 512-byte sectors, always. And the tree changes as hardware comes and goes: a USB stick appears as a new directory under `/sys/block`.

To keep the chapter's output the same on every machine, `make_fixture.py` writes a small fake `/sys` and `/proc` to `out/fixture`: three disks (a virtual disk, an optical drive, an NVMe drive), two network interfaces, four CPUs, and their attributes, in the layout the kernel documentation describes (`Documentation/ABI/stable/sysfs-block`; not fetched here, so the layout of this fixture is *from what the live machine shows*, which `test_ch12.py` also compares). This is what the fixture holds for the first disk:

<!-- run: find out/fixture/sys/block/vda out/fixture/sys/class/block/vda -type f | sort -->
```console
$ find out/fixture/sys/block/vda out/fixture/sys/class/block/vda -type f | sort
out/fixture/sys/block/vda/dev
out/fixture/sys/block/vda/device/model
out/fixture/sys/block/vda/queue/logical_block_size
out/fixture/sys/block/vda/queue/physical_block_size
out/fixture/sys/block/vda/queue/rotational
out/fixture/sys/block/vda/removable
out/fixture/sys/block/vda/ro
out/fixture/sys/block/vda/size
out/fixture/sys/block/vda/vda1/dev
out/fixture/sys/block/vda/vda1/partition
out/fixture/sys/block/vda/vda1/size
out/fixture/sys/block/vda/vda1/start
out/fixture/sys/block/vda/vda2/dev
out/fixture/sys/block/vda/vda2/partition
out/fixture/sys/block/vda/vda2/size
out/fixture/sys/block/vda/vda2/start
out/fixture/sys/class/block/vda/uevent
```

## 12.5 Building the inspection utility

`sysview` reads the tree. All paths are relative to a root (`--root DIR`, default `/`), so the same code runs on the fixture and on the real machine. Two small functions do the work: `attr` reads one attribute (null if it is missing), and `listDir` lists a directory:

<!-- listing: src/sysview.zig:21-32 -->
```zig
fn attr(comptime fmt: []const u8, args: anytype) ?[]const u8 {
    const p = path(fmt, args) catch return null;
    const text = sys.readFileAlloc(arena, p, 1 << 16) catch return null;
    return std.mem.trimEnd(u8, text, "\n ");
}

fn attrInt(comptime fmt: []const u8, args: anytype) ?u64 {
    const t = attr(fmt, args) orelse return null;
    return std.fmt.parseInt(u64, t, 10) catch null;
}

fn listDir(p: [:0]const u8) ![][:0]const u8 {
```

`block` prints one line per device: the number from `dev`, the size from `size` multiplied by 512, the flags, the model from `device/model`, and the partitions: the subdirectories that have a file named `partition`.

<!-- listing: src/sysview.zig:38-59 -->
```zig
fn block(out: *std.Io.Writer) !void {
    const names = listDir(try path("/sys/block", .{})) catch return error.NoSysfs;
    try out.print("{s:<10} {s:<7} {s:>14}  {s:<3} {s:<3} {s:<4} {s}\n", .{ "name", "maj:min", "bytes", "ro", "rm", "rota", "model / partitions" });
    for (names) |name| {
        const devnum = attr("/sys/block/{s}/dev", .{name}) orelse "?";
        // /sys/block/NAME/size counts 512-byte sectors whatever the device's logical sector size (kernel documentation, sysfs-block)
        const sectors = attrInt("/sys/block/{s}/size", .{name}) orelse 0;
        const ro = attr("/sys/block/{s}/ro", .{name}) orelse "?";
        const rm = attr("/sys/block/{s}/removable", .{name}) orelse "?";
        const rota = attr("/sys/block/{s}/queue/rotational", .{name}) orelse "?";
        const model = attr("/sys/block/{s}/device/model", .{name}) orelse "-";
        try out.print("{s:<10} {s:<7} {d:>14}  {s:<3} {s:<3} {s:<4} {s}", .{ name, devnum, sectors * 512, ro, rm, rota, model });
        // partitions are directories inside the device directory that have their own "partition" file
        const dirs = listDir(try path("/sys/block/{s}", .{name})) catch &.{};
        var first = true;
        for (dirs) |d| {
            if (attr("/sys/block/{s}/{s}/partition", .{ name, d }) == null) continue;
            try out.print("{s}{s}", .{ if (first) "  [" else " ", d });
            first = false;
        }
        if (!first) try out.print("]", .{});
        try out.print("\n", .{});
```

On the fixture:

<!-- run: ./zig-out/bin/sysview --root out/fixture block -->
```console
$ ./zig-out/bin/sysview --root out/fixture block
name       maj:min          bytes  ro  rm  rota model / partitions
nvme0n1    259:0    1000204886016  0   0   0    Fixture NVMe 1TB  [nvme0n1p1 nvme0n1p2]
sr0        11:0        1073741312  1   1   1    QEMU DVD-ROM
vda        252:0      21474836480  0   0   1    QEMU HARDDISK  [vda1 vda2]
```

The sizes are the file's sector counts times 512 (the optical drive's 2,097,151 sectors are 1,073,741,312 bytes, 512 bytes short of 1 GiB; the fixture's values are invented for the test, not real hardware). Network interfaces, processors and memory come from the same kind of files:

<!-- run: ./zig-out/bin/sysview --root out/fixture net -->
```console
$ ./zig-out/bin/sysview --root out/fixture net
name       address           state    mtu
eth0       52:54:00:12:34:56 up       1500
lo         00:00:00:00:00:00 unknown  65536
```

<!-- run: ./zig-out/bin/sysview --root out/fixture cpu -->
```console
$ ./zig-out/bin/sysview --root out/fixture cpu
online: 0-3
processors in /proc/cpuinfo: 4
model: Fixture CPU @ 3.00GHz
```

<!-- run: ./zig-out/bin/sysview --root out/fixture mem -->
```console
$ ./zig-out/bin/sysview --root out/fixture mem
MemTotal       8123456 KiB
MemAvailable   6543210 KiB
```

`MemTotal` in `/proc/meminfo` is printed with the unit "kB", which the kernel means as 1,024 bytes (I did not fetch the kernel's documentation of it; `test_ch12.py` checks it instead: `MemTotal` must agree with `getconf _PHYS_PAGES` times the page size to within one per cent, which is only true if the unit is 1,024 bytes), so the program prints KiB. On the real machine the same commands (without `--root`) print this machine's disks and interfaces: not pinned, because they differ, but `test_ch12.py` checks that the *set of devices, their sizes and their `ro` and `rm` flags* are exactly what `lsblk -a -b -dn -o NAME,SIZE,RO,RM` (`-a` because `lsblk` otherwise hides empty devices, such as an unused loop device with size 0) reports for every block device here. That comparison is the real test of the utility: an independent tool, run against the same kernel.

## 12.6 What udev adds

```text
   hardware appears            kernel                       udevd (user space)                       /dev, database
  +----------------+     +----------------+   uevent    +--------------------------+     +---------------------------+
  | USB stick      | --> | driver binds,  | ----------> | match against the rules  | --> | node /dev/sdb, aliases,   |
  | plugged in     |     | /sys entry made|  KEY=VALUE  | (/usr/lib/udev/rules.d)  |     | owner, mode, ACL,         |
  +----------------+     +----------------+             +--------------------------+     | properties (ID_MODEL ...) |
                                                                                         +---------------------------+
```

The kernel knows that a device exists, what it is and how to talk to it. It does not decide what to **call** it, who may use it, or what to do when it appears. A user-space daemon, **udev** (`systemd-udevd`), does. When the kernel finds a device it sends a **uevent** (a message with `KEY=VALUE` pairs, also stored in each device's `uevent` file); udev matches the event against **rules** (files in `/usr/lib/udev/rules.d` and `/etc/udev/rules.d`) and then creates the node's alias names, sets its owner, group and mode, attaches ACLs, and records properties in a database. Those rules are why a hot-plugged disk gets `root:disk 0660` and why the person sitting at the screen can use the sound card.

`sysview uevent` prints the kernel's side:

<!-- run: ./zig-out/bin/sysview --root out/fixture uevent nvme0n1p1 -->
```console
$ ./zig-out/bin/sysview --root out/fixture uevent nvme0n1p1
MAJOR     = 259
MINOR     = 1
DEVNAME   = nvme0n1p1
DEVTYPE   = partition
PARTN     = 1
```

On this machine, the same device seen by udev (`udevadm info -q property -n /dev/nvme0n1`, a subset; the output is not pinned):

```console
$ cat /sys/class/block/nvme0n1/uevent
MAJOR=259
MINOR=0
DEVNAME=nvme0n1
DEVTYPE=disk
DISKSEQ=9
$ udevadm info -q property -n /dev/nvme0n1 | grep -E '^(DEVNAME|DEVTYPE|MAJOR|MINOR|SUBSYSTEM)='
DEVNAME=/dev/nvme0n1
DEVTYPE=disk
MAJOR=259
MINOR=0
SUBSYSTEM=block
```

The shared fields agree; udev's `DEVNAME` is a full path and the kernel's is not; and udev adds the properties only user space can know (the model, the serial number and the persistent names under `/dev/disk/by-id`, which come from reading the device and from the rules). Exercise 6 checks exactly this. The division of labour is the point: the kernel says what the device *is*, udev says what to *call* it and who may *use* it.

## 12.7 Who may open it

A device node is a file, so the rule of Chapter 10 applies: the first class that matches decides (owner, group, other).

```text
   open(path, mode)
        |
        v
   +---------------------+  yes
   | process is root?    |------> allowed
   +---------------------+
        | no
        v
   +---------------------+  yes   the OWNER bits decide, and nothing else is looked at
   | uid == file owner?  |------> (even if the group or other bits would allow more)
   +---------------------+
        | no
        v
   +---------------------+  yes   the GROUP bits decide
   | file group is one of|------>
   | my groups?          |
   +---------------------+
        | no
        v
      the OTHER bits decide        (ACL entries, mounts and security modules can still change the answer)
```
 `devperm` implements the rule from the node's mode and the process's user and groups (read from `/proc/self/status`), asks the kernel with `faccessat`, and prints both answers:

<!-- listing: src/devperm.zig:38-47 -->
```zig
fn byMode(ids: Ids, st: sys.Stat, bit: u32) Verdict {
    if (ids.uid == 0) return .{ .allowed = true, .why = "root" };
    if (st.uid == ids.uid) return .{ .allowed = st.mode & (bit << 6) != 0, .why = "owner bits" };
    var in_group = st.gid == ids.gid;
    for (ids.groups) |g| if (g == st.gid) {
        in_group = true;
    };
    if (in_group) return .{ .allowed = st.mode & (bit << 3) != 0, .why = "group bits" };
    return .{ .allowed = st.mode & bit != 0, .why = "other bits" };
}
```

The decision has a simple core and three ways to be wrong. **Root** passes every check. **ACLs** add more entries than owner, group and other: a `+` after the mode in `ls -l` means the node has one. And **a read-only mount, capabilities and security modules** can refuse an access that the mode bits allow. On the machine that wrote this chapter:

```console
$ ls -l /dev/kvm /dev/nvme0n1
crw-rw----+ 1 root kvm  10, 232 Nov 17 10:23 /dev/kvm
brw-rw----  1 root disk 259,   0 Nov 15 07:42 /dev/nvme0n1
$ getfacl /dev/kvm
user::rw-
user:dakota:rw-
group::rw-
mask::rw-
```

Two nodes, two lessons. `/dev/nvme0n1` is `root:disk 0660`: the user who wrote this is not in group `disk`, so `devperm` and the kernel both say no, and the way to read the disk is *not* to join the group, which would allow destroying it (Chapter 11), but to work on images. `/dev/kvm` has an ACL entry `user:dakota:rw-`: the login manager (`systemd-logind`, through the `uaccess` tag that udev rules set: that is what the systemd documentation describes, which I did not fetch here; the ACL itself is what `getfacl` shows) grants the person sitting at the machine access to the devices they need. For this user the mode bits agree with the kernel, because they are *also* in group `kvm`; for a user who is only in the ACL, `devperm` would print `mode bits say no` and `the kernel says yes`, and the line below it, "something besides the mode bits decides". The test on files made here (all owned by the tester: only the owner bits matter) requires the two answers to agree for every mode from 000 to 600, and exercise 5 asks you to predict them first.

## 12.8 How the tests prove it

`test_ch12.py` checks what the prose cannot pin. The device numbers: every documented node is as documented. The character devices: the five behaviours. The pseudo-terminal: window size, echo, and no echo. The utility against an independent tool: `sysview block` and `lsblk` list the same devices with the same sizes and flags. The permission rule against the kernel: `devperm`'s mode-bit answer equals `faccessat`'s on files of six modes and on three system files. What is not tested: a hot-plugged device (the fixture is static; the challenge writes a watcher and tests it by changing the fixture), real hardware attributes other than disks, and anything that needs root.

## 12.9 Guided exercises

Each has a solution in `book_003/exercises/solutions/ch12/` and is re-derived by `check_ch12.py`. Build the chapter first.

1. **Read the numbers.** From `ls -l /dev/null /dev/zero /dev/full /dev/random /dev/urandom`, give each node's major and minor, and find in `/proc/devices` what driver the major selects.
2. **`/dev/full` as a test tool.** Write a program that writes a line to a path given on the command line. It must notice a failed write, say so on standard error, and exit with a non-zero status. Test it on `/dev/full` and on `/dev/null`.
3. **A pty of your own.** Write a program that opens a pseudo-terminal, sets the window to 30 rows by 100 columns on the master, and prints what the slave reports.
4. **Block sizes.** Add the logical and physical block size (`queue/logical_block_size`, `queue/physical_block_size`) to a program that prints them for every device of a root directory. Which fixture device has different values, and why can a physical sector be larger than a logical one?
5. **Who may open it?** For files you own with modes 000, 200, 400, 600, 040 and 004, predict whether you can read and write each. Then run `devperm`.
6. **The kernel's view and udev's.** For one block device of your machine, compare `sysview uevent NAME` with `udevadm info -q property -n /dev/NAME`. Which fields are shared, and which does only udev know?

## 12.10 Independent challenge: `devwatch`

Real hot-plug detection listens on a netlink socket for kernel uevents. Write the portable, testable version: `devwatch ROOT POLLS INTERVAL_MS` takes a snapshot of `ROOT/sys/block`, sleeps, takes another, and prints `added NAME` or `removed NAME` for every difference, for the given number of polls. Test it on a copy of the fixture by creating and removing a directory while it runs. What are the limits of polling (what can it miss, and what does it cost)?

## 12.11 Documentation exercise

1. In `null(4)` and `full(4)`, find the sentences that say what `read` and `write` do on `/dev/null` and `/dev/full`, and compare them with what `chardev` printed.
2. In `proc(5)`, find the format of `/proc/devices`, and find the major numbers of `mem` and `pts` on your machine.
3. In the kernel documentation for sysfs-block, find the unit of `size`, and verify it with `lsblk -b` as Chapter 11's documentation exercise did, this time through `sysview`.

## 12.12 Summary

- A device node holds a type and two numbers; the major selects the driver, the minor the device. The node's presence says nothing about the hardware.
- `read` and `write` carry bytes; `ioctl` carries everything else. A request number encodes the direction, the argument size, a type byte and a number.
- A pseudo-terminal is a master/slave pair with a line discipline between them: it echoes, edits and translates unless told not to.
- `/sys` describes devices as a tree of text attributes (one value per file, sizes in 512-byte sectors); `/proc` describes processes and the machine. Parse them with a reader that reads until `read` returns 0, never with `st_size`.
- udev names the devices and sets their permissions according to rules; the kernel only says what exists.
- Access is decided by owner, group, other: and by ACLs and mounts too. A tool that computes the simple answer and asks the kernel for the real one shows where they differ.

**What to carry forward.** `sysview` and `devperm` are the first pieces of the device inspection you will want in every systems project (Project 5's bare-metal program talks to devices *without* an operating system between: Chapter 19). The habit to keep: when you read a device description from the kernel, compare it with an independent tool on the same machine, and when you build a parser for a system file, run it against a fixture first.
