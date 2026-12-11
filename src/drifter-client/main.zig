const globals = @import("globals.zig");
const std = @import("std");
const wl = @import("wayland").client.wl;
const Context = @import("Context.zig");

pub fn main() !void {
    globals.init();
    defer globals.deinit();

    const ctx: *Context = .init(globals.alloc);
    defer ctx.deinit();

    const display = try wl.Display.connect(null);
    defer display.disconnect();

    const registry = try display.getRegistry();
    registry.setListener(*Context, Context.registryListener, ctx);

    if (display.roundtrip() != .SUCCESS) std.process.fatal("Roundtrip failed.", .{});

    while (display.dispatch() == .SUCCESS) {}
}
