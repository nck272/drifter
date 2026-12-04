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

    const ctx: *drifter.Context = .init(alloc);
    defer ctx.deinit();
    ctx.config.parse(args[1..]);

    const display = try wl.Display.connect(null);
    defer display.disconnect();

    try drifter.setup(display, ctx);

    if (display.roundtrip() != .SUCCESS) std.process.fatal("Roundtrip failed.", .{});

    while (display.dispatch() == .SUCCESS) {
        try drifter.render(alloc, ctx);
    }
}
