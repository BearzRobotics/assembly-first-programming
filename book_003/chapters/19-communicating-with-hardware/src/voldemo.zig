//! Two loops that wait for a device to clear bit 0 of a status word. They differ in one word: `volatile`.
export fn wait_plain(status: *u32) void {
    while (status.* & 1 != 0) {}
}
export fn wait_volatile(status: *volatile u32) void {
    while (status.* & 1 != 0) {}
}
