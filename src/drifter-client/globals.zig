const builtin = @import("builtin");
const std = @import("std");

var arena: if (builtin.mode == .debug) std.heap.SafeAllocator else std.heap.ArenaAllocator = undefined;
var threaded: std.Io.Threaded = undefined;

pub var alloc: std.mem.Allocator = undefined;
pub var io: std.Io = undefined;

pub fn init() void {
    arena = if (builtin.mode == .debug) .init(std.heap.c_allocator, .{}) else .init(std.heap.c_allocator);
    alloc = arena.allocator();

    threaded = .init(alloc, .{});
    io = threaded.io();
}

pub fn deinit() void {
    threaded.deinit();
    const leaks = arena.deinit();
    if (leaks > 0) {
        std.debug.print("Memory leaks: {d}!", .{leaks});
    }
}

pub fn logOOM() noreturn {
    std.process.fatal("Out of memory!", .{});
}
