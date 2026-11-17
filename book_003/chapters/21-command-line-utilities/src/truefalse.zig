//! true and false: the two smallest programs that matter. Their whole interface is the exit status.
const zu = @import("zu.zig");

pub const yes = struct {
    pub fn run(ctx: *zu.Ctx) u8 {
        _ = ctx;
        return 0;
    }
};
pub const no = struct {
    pub fn run(ctx: *zu.Ctx) u8 {
        _ = ctx;
        return 1;
    }
};
