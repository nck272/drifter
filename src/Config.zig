const std = @import("std");
const Context = @import("Context.zig");

path: [:0]const u8,
mode: Context.BgMode,

pub const default: @This() = .{
    .path = undefined,
    .mode = .stretch,
};

pub fn parse(self: *@This(), args: []const [:0]const u8) void {
    for (args, 0..args.len) |arg, i| {
        if (i == 0) {
            self.path = arg;
            continue;
        } else if (i == 1) {
            if (std.mem.eql(u8, "--stretch", arg)) {
                self.mode = .stretch;
            } else if (std.mem.eql(u8, "--fill", arg)) {
                self.mode = .fill;
            } else if (std.mem.eql(u8, "--fit", arg)) {
                self.mode = .fit;
            } else if (std.mem.eql(u8, "--center", arg)) {
                self.mode = .center;
            } else if (std.mem.eql(u8, "--tile", arg)) {
                self.mode = .tile;
            } else {
                std.process.fatal("Invalid arguments", .{});
            }
        }
    }
}
