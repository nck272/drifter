const globals = @import("globals.zig");
const drifter = @import("drifter");
const drifter_api = @import("drifter-api");
const dirfter_server = @import("drifter-server");
const std = @import("std");
const assert = std.debug.assert;

const wayland = @import("wayland");
const wl = wayland.client.wl;

const log = std.log.scoped(.client);

pub fn main(init: std.process.Init.Minimal) !void {
    globals.init(init.environ);
    defer globals.deinit();

    const args = try init.args.toSlice(globals.alloc);
    defer globals.alloc.free(args);

    var buf: [1024]u8 = undefined;
    const req = drifter_api.parse(args[1..], &buf);
    switch (req) {
        .exec_file, .exec_dir => try start_server(globals.io, req),
        .cli_create,
        .cli_goto,
        .cli_next,
        .cli_prev,
        .cli_update_path,
        .cli_update_mode,
        => try drifter_api.call(globals.io, req),
        else => std.process.fatal("invalid request: {s}", .{@tagName(req)}),
    }
}

pub fn start_server(io: std.Io, req: drifter_api.Request) !void {
    const run_opts: dirfter_server.RunOptions = switch (req) {
        .exec_dir => .{ .dir = .{
            .path = req.exec_dir.path,
            .mode = req.exec_dir.mode,
            .sort = req.exec_dir.sort,
        } },
        .exec_file => .{
            .file = .{
                .path = req.exec_file.path,
                .mode = req.exec_file.mode,
            },
        },
        else => std.process.fatal("invalid request for server: {s}", .{@tagName(req)}),
    };
    const server = dirfter_server.init(globals.alloc, run_opts) catch |err| {
        std.log.err("could not start drifter-server: {}", .{err});
        return error.FailToStartServer;
    };
    defer server.deinit();
    try server.run(io);
}
