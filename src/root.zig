const std = @import("std");

const wayland = @import("wayland");
const zwlr = wayland.client.zwlr;
const wl = wayland.client.wl;
const wp = wayland.client.wp;

const cairo = @import("cairo.zig");
pub const drifter = @import("drifter.zig");
pub const Config = drifter.Config;
const State = drifter.State;

const log = std.log.scoped(.drifter);

var state: *State = undefined;

pub fn init(alloc: std.mem.Allocator, display: ?*anyopaque, cfg: Config) !void {
    const display_ptr: *wl.Display = @ptrCast(display.?);
    state = State.init(alloc, cfg);

    const registry = try display_ptr.getRegistry();
    registry.setListener(*State, drifter.registryListener, state);
}

pub fn deinit() void {
    state.deinit();
}

pub fn update(cfg: Config) void {
    state.output.config = cfg;
}

pub fn create(alloc: std.mem.Allocator) !*cairo.Surface {
    const surface: *cairo.Surface = .createFromPng(alloc, state.output.config.path);

    const status = surface.status();
    if (status != .success) {
        surface.destroy();
        log.err("failed to read background image: {s}", .{@tagName(status)});
        return error.CreateSurfaceFailed;
    }

    return surface;
}

pub fn render(alloc: std.mem.Allocator, surface: *cairo.Surface) void {
    const out = state.output;
    if (out.needs_ack) {
        out.needs_ack = false;

        std.debug.assert(out.layer_surface != null);
        out.layer_surface.?.ackConfigure(out.configure_serial);
    }

    if (out.width <= 0 or out.height <= 0) return;

    var buffer_width: u32 = 0;
    var buffer_height: u32 = 0;
    drifter.getBufferSize(out, &buffer_width, &buffer_height);

    const buf: ?*wl.Buffer = drifter.drawBuffer(
        alloc,
        out,
        surface,
        buffer_width,
        buffer_height,
    );
    defer if (buf) |b| b.destroy();
    if (buf == null) return;

    out.surface.?.attach(buf, 0, 0);
    out.surface.?.damageBuffer(0, 0, @intCast(buffer_width), @intCast(buffer_height));

    if (out.viewport) |vp| {
        vp.setDestination(@intCast(out.width), @intCast(out.height));
    } else {
        out.surface.?.setBufferScale(out.scale);
    }

    out.surface.?.commit();
}
