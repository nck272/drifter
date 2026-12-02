const std = @import("std");
const drifter = @import("drifter");
const globals = @import("globals.zig");

const log = std.log.scoped(.drifter);

pub fn main(init: std.process.Init.Minimal) !void {
    globals.init();

    var debug_alloc = std.heap.DebugAllocator(.{}){};
    defer {
        const check = debug_alloc.deinit();
        if (check == .leak) {
            std.debug.print("Memory leak!", .{});
        }
    }

    const args = init.args.toSlice(globals.alloc) catch std.process.fatal("Out of memory!", .{});
    if (args.len < 2) std.process.fatal("missing arguments", .{});
    defer globals.alloc.free(args);

    const cfg = try parse(args[1..]);

    try drifter.init(globals.alloc, cfg);
    defer drifter.deinit();

    drifter.update(cfg);

    while (drifter.dispatch()) {
        drifter.redraw(globals.alloc);
        drifter.render(globals.alloc);
    }
}

fn parse(args: []const [:0]const u8) !drifter.Config {
    var state: enum { default, mode } = .default;
    var cfg: drifter.Config = .default;
    for (args, 0..args.len) |arg, i| {
        switch (state) {
            .default => {
                if (i == 0) {
                    cfg.path = arg;
                    continue;
                }

                if (std.mem.eql(u8, "--mode", arg)) {
                    state = .mode;
                    continue;
                }
            },
            .mode => {
                if (std.mem.eql(u8, "stretch", arg)) {
                    cfg.mode = .stretch;
                } else if (std.mem.eql(u8, "fill", arg)) {
                    cfg.mode = .fill;
                } else if (std.mem.eql(u8, "fit", arg)) {
                    cfg.mode = .fit;
                } else if (std.mem.eql(u8, "center", arg)) {
                    cfg.mode = .center;
                } else if (std.mem.eql(u8, "tile", arg)) {
                    cfg.mode = .tile;
                } else {
                    return error.InvalidBackgroundMode;
                }

                state = .default;
            },
        }
    }

    return cfg;
}
