const std = @import("std");
const drifter = @import("drifter");
const wayland = @import("wayland");
const wl = wayland.client.wl;

pub fn main(init: std.process.Init.Minimal) !void {
    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const alloc = arena.allocator();

    var debug_alloc = std.heap.DebugAllocator(.{}){};
    defer {
        const check = debug_alloc.deinit();
        if (check == .leak) {
            std.debug.print("Memory leak!", .{});
        }
    }

    const args = init.args.toSlice(alloc) catch std.process.fatal("Out of memory!", .{});
    if (args.len < 2) std.process.fatal("missing arguments", .{});
    defer alloc.free(args);

    const cfg = try parse(args[1..]);
    const state: *drifter.State = .init(alloc);
    defer state.deinit();

    const display = try wl.Display.connect(null);
    defer display.disconnect();

    try drifter.init(display, state);

    if (display.roundtrip() != .SUCCESS) std.process.fatal("Roundtrip failed.", .{});

    const surface = try drifter.create(alloc, cfg.path);
    errdefer surface.destroy();

    while (display.dispatch() == .SUCCESS) {
        drifter.render(surface, state, alloc, cfg.mode);
    }
}

pub const Config = struct {
    path: [:0]const u8,
    mode: drifter.BgMode,

    pub const default: @This() = .{
        .path = undefined,
        .mode = .stretch,
    };
};

fn parse(args: []const [:0]const u8) !Config {
    var state: enum { default, mode } = .default;
    var cfg: Config = .default;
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
