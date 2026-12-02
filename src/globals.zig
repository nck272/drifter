const std = @import("std");

pub var alloc: std.mem.Allocator = undefined;
pub var io: std.Io = undefined;

pub fn init() void {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    alloc = arena.allocator();

    var threaded: std.Io.Threaded = .init(alloc, .{});
    defer threaded.deinit();
    io = threaded.io();
}
