const std = @import("std");
const cairo = @import("cairo.zig");

const pool_buffer = @import("pool-buffer.zig");
const Context = @import("Context.zig");
const Output = @import("Output.zig");
const Surface = cairo.Surface;

const wayland = @import("wayland");
const zwlr = wayland.client.zwlr;
const wl = wayland.client.wl;
const wp = wayland.client.wp;

const log = std.log.scoped(.drifter);

const FRACT_DENOM = 120;

pub fn setup(display: ?*anyopaque, ctx: *Context) !void {
    const display_ptr: *wl.Display = @ptrCast(display.?);

    const registry = try display_ptr.getRegistry();
    registry.setListener(*Context, Context.registryListener, ctx);
}

pub fn render(
    alloc: std.mem.Allocator,
    ctx: *Context,
) !void {
    const out = ctx.output;
    if (out.needs_ack) {
        out.needs_ack = false;

        std.debug.assert(out.layer_surface != null);
        out.layer_surface.?.ackConfigure(out.configure_serial);
    }

    if (out.width <= 0 or out.height <= 0) return;

    const surface: *Surface = .createFromPng(alloc, ctx.config.path);

    if (surface.status() != .success) {
        surface.destroy();
        return surface.err();
    }

    if (ctx.surface) |sf| sf.destroy();
    ctx.surface = surface;

    var buffer_width: u32 = 0;
    var buffer_height: u32 = 0;
    getBufferSize(out, &buffer_width, &buffer_height);

    const buf: ?*wl.Buffer = drawBuffer(
        alloc,
        out,
        ctx.surface.?,
        buffer_width,
        buffer_height,
        ctx.config.mode,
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

pub fn getBufferSize(out: *Output, buffer_width: *u32, buffer_height: *u32) void {
    if (out.pref_fract_scale > 0 and out.ctx.viewporter != null) {
        buffer_width.* = (out.width * out.pref_fract_scale + FRACT_DENOM / 2) / FRACT_DENOM;
        buffer_height.* = (out.height * out.pref_fract_scale + FRACT_DENOM / 2) / FRACT_DENOM;
    } else {
        buffer_width.* = out.width * @as(u32, @intCast(out.scale));
        buffer_height.* = out.height * @as(u32, @intCast(out.scale));
    }
}

pub fn drawBuffer(
    alloc: std.mem.Allocator,
    out: *Output,
    surface: *cairo.Surface,
    buffer_width: u32,
    buffer_height: u32,
    mode: Context.BgMode,
) ?*wl.Buffer {
    const pool_buf = alloc.create(pool_buffer) catch std.process.fatal("Out of memory!", .{});
    pool_buf.init(
        alloc,
        out.ctx.shm,
        @intCast(buffer_width),
        @intCast(buffer_height),
        .xrgb8888,
    ) catch |err| {
        log.err("failed to create pool buffer: {}", .{err});
        return null;
    };
    defer pool_buf.deinit(alloc);

    const cairo_ = pool_buf.cairo_;
    std.debug.assert(cairo_ != null);
    cairo_.?.paint();

    renderBackgroundImage(alloc, cairo_.?, surface, buffer_width, buffer_height, mode);

    const wl_buff: ?*wl.Buffer = pool_buf.buffer;
    pool_buf.buffer = null;

    return wl_buff;
}

fn renderBackgroundImage(
    alloc: std.mem.Allocator,
    cairo_: *cairo.Cairo,
    surface: *cairo.Surface,
    buffer_width: u32,
    buffer_height: u32,
    mode: Context.BgMode,
) void {
    const iw: f64 = @floatFromInt(surface.getWidth());
    const ih: f64 = @floatFromInt(surface.getHeight());
    const bw: f64 = @floatFromInt(buffer_width);
    const bh: f64 = @floatFromInt(buffer_height);

    switch (mode) {
        .stretch => {
            cairo_.save();
            cairo_.scale(bw / iw, bh / ih);
            cairo_.setSourceSurface(surface, 0, 0);
        },
        .fill => {
            const window_ratio: f64 = bw / bh;
            const bg_ratio: f64 = iw / ih;

            if (window_ratio > bg_ratio) {
                const scale: f64 = bw / iw;
                cairo_.scale(scale, scale);
                cairo_.setSourceSurface(surface, 0, bh / 2 / scale - ih / 2);
            } else {
                const scale: f64 = bh / ih;
                cairo_.scale(scale, scale);
                cairo_.setSourceSurface(surface, bw / 2 / scale - iw / 2, 0);
            }
        },
        .fit => {
            const window_ratio: f64 = bw / bh;
            const bg_ratio: f64 = iw / ih;

            if (window_ratio > bg_ratio) {
                const scale: f64 = bh / ih;
                cairo_.scale(scale, scale);
                cairo_.setSourceSurface(surface, bw / 2 / scale - iw / 2, 0);
            } else {
                const scale: f64 = bw / iw;
                cairo_.scale(scale, scale);
                cairo_.setSourceSurface(surface, 0, bh / 2 / scale - ih / 2);
            }
        },
        .center => {
            cairo_.setSourceSurface(surface, bw / 2 - iw / 2, bh / 2 - ih / 2);
        },
        .tile => {
            const pattern: *cairo.Pattern = .createForSurface(alloc, surface);
            pattern.setExtend(.repeat);
            cairo_.setSource(pattern);
            pattern.destroy(alloc);
        },
        else => {},
    }
    cairo_.paint();
    cairo_.restore();
}
