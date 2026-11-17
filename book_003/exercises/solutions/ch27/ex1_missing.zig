//! Exercise 1, second half: the same switch with the prong for NoSpace left out. It must not compile.
const lib = @import("lib");
const sys = lib.sys;

fn classify(e: sys.Error) u8 {
    return switch (e) {
        error.Interrupted => 0,
        error.WouldBlock => 1,
        error.AccessDenied, error.NotFound, error.Exists, error.BrokenPipe, error.TooManyOpenFiles, error.IoError, error.Unexpected => 2,
        error.BadDescriptor, error.InvalidArgument => 3,
    };
}

pub fn main() void {
    _ = classify(error.Interrupted);
}
