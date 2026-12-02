const std = @import("std");

var arena: std.heap.ArenaAllocator = undefined;
var threaded: std.Io.Threaded = undefined;

pub var alloc: std.mem.Allocator = undefined;
pub var io: std.Io = undefined;

pub fn init() void {
    arena = .init(std.heap.page_allocator);
    alloc = arena.allocator();

    threaded = .init(alloc, .{});
    io = threaded.io();
}

pub fn deinit() void {
    arena.deinit();
    threaded.deinit();
}
