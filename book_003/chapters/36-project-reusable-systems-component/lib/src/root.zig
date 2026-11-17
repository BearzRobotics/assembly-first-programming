//! ztimer as a Zig module: `const ztimer = @import("ztimer");` then `ztimer.Timers`.  (The C interface is in capi.zig.)
const core = @import("ztimer.zig");
pub const Timers = core.Timers;
pub const Handle = core.Handle;
pub const Error = core.Error;
pub const Slot = core.Slot;
