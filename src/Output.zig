const std = @import("std");
const wayland = @import("wayland");
const wl = wayland.client.wl;
const wp = wayland.client.wp;
const zwlr = wayland.client.zwlr;

const Context = @import("Context.zig");

wl_name: u32,
wl_output: ?*wl.Output,
ctx: *Context,
name: []const u8,
identifier: []const u8,

surface: ?*wl.Surface,
layer_surface: ?*zwlr.LayerSurfaceV1,
viewport: ?*wp.Viewport,
fract_scale: ?*wp.FractionalScaleV1,

alloc: std.mem.Allocator,
width: u32,
height: u32,
scale: i32,
pref_fract_scale: u32,
configure_serial: u32,
needs_ack: bool,

pub fn init(alloc: std.mem.Allocator, ctx: *Context) *@This() {
    const self = alloc.create(@This()) catch logOOM();
    self.* = .{
        .alloc = alloc,
        .wl_name = 0,
        .wl_output = null,
        .ctx = ctx,
        .name = undefined,
        .identifier = undefined,

        .surface = null,
        .layer_surface = null,
        .viewport = null,
        .fract_scale = null,

        .width = 0,
        .height = 0,
        .scale = 0,
        .pref_fract_scale = 0,
        .configure_serial = 0,
        .needs_ack = false,
    };
    return self;
}

pub fn deinit(self: *@This()) void {
    if (self.layer_surface) |ls| ls.destroy();
    if (self.surface) |s| s.destroy();
    if (self.viewport) |vp| vp.destroy();
    if (self.fract_scale) |fs| fs.destroy();

    std.debug.assert(self.wl_output != null);
    self.wl_output.?.destroy();

    const alloc = self.alloc;
    alloc.free(self.name);
    alloc.free(self.identifier);
    alloc.destroy(self);
}

pub fn listener(_: *wl.Output, event: wl.Output.Event, output: *@This()) void {
    switch (event) {
        .done => {
            if (output.layer_surface == null) output.createLayerSurface();
        },
        .scale => |factor| {
            output.scale = factor.factor;
        },
        .name => |name_t| {
            const name = std.mem.span(name_t.name);
            output.name = output.alloc.dupe(u8, name) catch logOOM();
        },
        .description => |desc_t| {
            const desc = std.mem.span(desc_t.description);
            output.identifier = output.alloc.dupe(u8, desc) catch logOOM();
        },
        else => {},
    }
}

fn createLayerSurface(self: *@This()) void {
    self.surface = self.ctx.compositor.?.createSurface() catch logOOM();
    std.debug.assert(self.surface != null);

    const input_region = self.ctx.compositor.?.createRegion() catch logOOM();
    self.surface.?.setInputRegion(input_region);
    input_region.destroy();

    if (self.ctx.fract_scale_manager) |fcm| {
        self.fract_scale = fcm.getFractionalScale(self.surface.?) catch logOOM();
        std.debug.assert(self.fract_scale != null);
        self.fract_scale.?.setListener(*@This(), fractScaleListener, self);
    }

    if (self.ctx.viewporter) |vpr| {
        if (self.ctx.fract_scale_manager != null) {
            self.viewport = vpr.getViewport(self.surface.?) catch logOOM();
        }
    }

    self.layer_surface = self.ctx.layer_shell.?.getLayerSurface(
        self.surface.?,
        self.wl_output,
        .background,
        "wallpaper",
    ) catch logOOM();
    std.debug.assert(self.layer_surface != null);
    self.layer_surface.?.setSize(0, 0);
    self.layer_surface.?.setAnchor(.{
        .top = true,
        .right = true,
        .bottom = true,
        .left = true,
    });
    self.layer_surface.?.setExclusiveZone(-1);
    self.layer_surface.?.setListener(*@This(), layerSurfaceListener, self);
    self.surface.?.commit();
}

fn fractScaleListener(
    _: *wp.FractionalScaleV1,
    event: wp.FractionalScaleV1.Event,
    output: *@This(),
) void {
    switch (event) {
        .preferred_scale => |preferred_scale| {
            output.pref_fract_scale = preferred_scale.scale;
        },
    }
}

fn layerSurfaceListener(
    _: *zwlr.LayerSurfaceV1,
    event: zwlr.LayerSurfaceV1.Event,
    output: *@This(),
) void {
    switch (event) {
        .configure => |conf| {
            output.width = conf.width;
            output.height = conf.height;
            output.configure_serial = conf.serial;
            output.needs_ack = true;
        },
        .closed => {
            output.deinit();
        },
    }
}

fn logOOM() noreturn {
    std.process.fatal("Out of memory!", .{});
}
