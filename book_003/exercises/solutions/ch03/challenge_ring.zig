// Independent challenge: a fixed-capacity ring buffer that is a generic type. API (the checker's tests use exactly this):
//   Ring(T, N).init() Self      push(self, v) error{Full}!void      pop(self) ?T      len(self) usize      isFull(self) bool
const std = @import("std");

pub fn Ring(comptime T: type, comptime N: usize) type {
    comptime std.debug.assert(N > 0);
    return struct {
        items: [N]T = undefined,
        head: usize = 0, // index of the oldest element
        count: usize = 0,
        const Self = @This();

        pub fn init() Self {
            return .{};
        }
        pub fn push(self: *Self, v: T) error{Full}!void {
            if (self.count == N) return error.Full;
            self.items[(self.head + self.count) % N] = v;
            self.count += 1;
        }
        pub fn pop(self: *Self) ?T {
            if (self.count == 0) return null;
            const v = self.items[self.head];
            self.head = (self.head + 1) % N;
            self.count -= 1;
            return v;
        }
        pub fn len(self: Self) usize {
            return self.count;
        }
        pub fn isFull(self: Self) bool {
            return self.count == N;
        }
    };
}
