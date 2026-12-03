const std = @import("std");

const wayland = @import("wayland");
const zwlr = wayland.client.zwlr;
const wl = wayland.client.wl;
const wp = wayland.client.wp;

const cairo = @import("cairo.zig");
pub const Surface = cairo.Surface;

const drifter = @import("drifter.zig");
pub const State = drifter.State;
pub const BgMode = drifter.BgMode;

const log = std.log.scoped(.drifter);

pub fn init(display: ?*anyopaque, state: *State) !void {
    const display_ptr: *wl.Display = @ptrCast(display.?);

    const registry = try display_ptr.getRegistry();
    registry.setListener(*State, drifter.registryListener, state);
}

pub fn create(alloc: std.mem.Allocator, path: [:0]const u8) Surface.SurfaceError!*Surface {
    const surface: *Surface = .createFromPng(alloc, path);

    if (surface.status() != .success) {
        surface.destroy();
        return surface.err();
    }

    return surface;
}

pub fn render(
    alloc: std.mem.Allocator,
    surface: *Surface,
    state: *State,
    mode: BgMode,
) void {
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
        mode,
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
