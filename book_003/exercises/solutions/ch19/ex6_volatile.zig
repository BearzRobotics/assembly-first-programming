//! Exercise 6: the same waiting loop written three ways. Which ones read the status word on every pass?
export fn wait_plain(status: *u32) void {
    while (status.* & 1 != 0) {}
}
export fn wait_volatile(status: *volatile u32) void {
    while (status.* & 1 != 0) {}
}
export fn wait_atomic(status: *u32) void {
    while (@atomicLoad(u32, status, .monotonic) & 1 != 0) {}
}
