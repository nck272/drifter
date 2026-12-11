const builtin = @import("builtin");
const std = @import("std");

var arena: if (builtin.mode == .debug) std.heap.SafeAllocator else std.heap.ArenaAllocator = undefined;
var threaded: std.Io.Threaded = undefined;

pub var alloc: std.mem.Allocator = undefined;
pub var io: std.Io = undefined;
pub var env_map: std.process.Environ.Map = undefined;

pub fn init(environ: std.process.Environ) void {
    arena = if (builtin.mode == .debug) .init(std.heap.c_allocator, .{}) else .init(std.heap.c_allocator);
    alloc = arena.allocator();

    threaded = .init(alloc, .{});
    io = threaded.io();

    env_map = environ.createMap(alloc) catch logOOM();
}

pub fn deinit() void {
    threaded.deinit();
    env_map.deinit();
    const leaks = arena.deinit();
    if (leaks > 0) {
        std.debug.print("Memory leaks: {d}!", .{leaks});
    }
}

pub fn enumFromStr(comptime T: type, content: []const u8) !T {
    if (@typeInfo(T) != .@"enum") @compileError("Must be enum");
    inline for (@typeInfo(T).@"enum".field_names) |name| {
        if (std.mem.eql(u8, content, name)) return @field(T, name);
    }
    return error.InvalidEnumName;
}

pub fn logOOM() noreturn {
    std.process.fatal("Out of memory!", .{});
}
