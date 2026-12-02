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

var state: ?*State = null;
var display: ?*wl.Display = null;
var surface: ?*cairo.Surface = null;
var should_redraw = false;

pub fn init(alloc: std.mem.Allocator, cfg: Config) !void {
    display = try wl.Display.connect(null);
    state = State.init(alloc, cfg);

    const registry = try display.?.getRegistry();
    registry.setListener(*State, drifter.registryListener, state.?);

    if (display.?.roundtrip() != .SUCCESS) std.process.fatal("Roundtrip failed.", .{});
}

pub fn dispatch() bool {
    return display.?.dispatch() == .SUCCESS;
}

pub fn deinit() void {
    if (display) |d| d.disconnect();
    if (state) |st| st.deinit();
}

pub fn update(cfg: Config) void {
    std.debug.assert(state != null);
    state.?.output.config = cfg;
}

pub fn redraw(alloc: std.mem.Allocator) void {
    std.debug.assert(state != null);

    if (surface) |sf| sf.destroy(alloc);
    surface = .createFromPng(alloc, state.?.output.config.path);

    const status = surface.?.status();
    if (status != .success) {
        log.err("failed to read background image: {s}", .{@tagName(status)});
        return;
    }

    should_redraw = true;
}

pub fn render(alloc: std.mem.Allocator) void {
    std.debug.assert(state != null);
    std.debug.assert(surface != null);

    const out = state.?.output;
    if (out.needs_ack) {
        log.debug("acknowledge", .{});
        out.needs_ack = false;

        std.debug.assert(out.layer_surface != null);
        out.layer_surface.?.ackConfigure(out.configure_serial);
    }

    if (out.width <= 0 or out.height <= 0) return;

    var buffer_width: u32 = 0;
    var buffer_height: u32 = 0;
    drifter.getBufferSize(out, &buffer_width, &buffer_height);

    var buf: ?*wl.Buffer = null;
    defer if (buf) |b| b.destroy();
    if (should_redraw or
        (buffer_width != out.buffer_width or buffer_height != out.buffer_height))
    {
        buf = drifter.drawBuffer(
            alloc,
            out,
            surface.?,
            buffer_width,
            buffer_height,
        );
        if (buf == null) return;

        out.surface.?.attach(buf, 0, 0);
        out.surface.?.damageBuffer(0, 0, @intCast(buffer_width), @intCast(buffer_height));

        out.buffer_width = buffer_width;
        out.buffer_height = buffer_height;

        if (should_redraw) should_redraw = false;
    }

    if (out.viewport) |vp| {
        vp.setDestination(@intCast(out.width), @intCast(out.height));
    } else {
        out.surface.?.setBufferScale(out.scale);
    }

    out.surface.?.commit();
}
