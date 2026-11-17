// The same table WITHOUT @setEvalBranchQuota: the compiler refuses a compile-time loop that long (section 3.4).
const crc_table = blk: {
    var t: [256]u32 = undefined;
    for (0..256) |i| {
        var c: u32 = @intCast(i);
        for (0..8) |_| c = if (c & 1 != 0) 0xEDB88320 ^ (c >> 1) else c >> 1;
        t[i] = c;
    }
    break :blk t;
};

pub fn main() void {
    _ = crc_table[1];
}
