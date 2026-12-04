const std = @import("std");
const wayland = @import("wayland");
const wl = wayland.client.wl;
const wp = wayland.client.wp;
const zwlr = wayland.client.zwlr;
const cairo = @import("cairo.zig");

const Output = @import("Output.zig");
const Config = @import("Config.zig");

output: *Output,
config: Config,

surface: ?*cairo.Surface,
compositor: ?*wl.Compositor,
shm: ?*wl.Shm,
layer_shell: ?*zwlr.LayerShellV1,
viewporter: ?*wp.Viewporter,
single_pixel_buffer_manager: ?*wp.SinglePixelBufferManagerV1,
fract_scale_manager: ?*wp.FractionalScaleManagerV1,

pub const BgMode = enum {
    stretch,
    fill,
    fit,
    center,
    tile,
    none,
};

pub fn init(alloc: std.mem.Allocator) *@This() {
    const self = alloc.create(@This()) catch logOOM();
    self.* = .{
        .output = .init(alloc, self),
        .config = .default,
        .surface = null,
        .compositor = null,
        .shm = null,
        .layer_shell = null,
        .viewporter = null,
        .single_pixel_buffer_manager = null,
        .fract_scale_manager = null,
    };
    return self;
}

pub fn deinit(self: *@This()) void {
    self.output.deinit();
}

pub fn registryListener(
    registry: *wl.Registry,
    event: wl.Registry.Event,
    ctx: *@This(),
) void {
    switch (event) {
        .global => |ev| {
            if (std.mem.orderZ(u8, wl.Compositor.interface.name, ev.interface) == .eq) {
                ctx.compositor = registry.bind(
                    ev.name,
                    wl.Compositor,
                    ev.version,
                ) catch logOOM();
            } else if (std.mem.orderZ(u8, wl.Shm.interface.name, ev.interface) == .eq) {
                ctx.shm = registry.bind(
                    ev.name,
                    wl.Shm,
                    ev.version,
                ) catch logOOM();
            } else if (std.mem.orderZ(u8, zwlr.LayerShellV1.interface.name, ev.interface) == .eq) {
                ctx.layer_shell = registry.bind(
                    ev.name,
                    zwlr.LayerShellV1,
                    ev.version,
                ) catch logOOM();
            } else if (std.mem.orderZ(u8, wp.Viewporter.interface.name, ev.interface) == .eq) {
                ctx.viewporter = registry.bind(
                    ev.name,
                    wp.Viewporter,
                    ev.version,
                ) catch logOOM();
            } else if (std.mem.orderZ(u8, wp.SinglePixelBufferManagerV1.interface.name, ev.interface) == .eq) {
                ctx.single_pixel_buffer_manager = registry.bind(
                    ev.name,
                    wp.SinglePixelBufferManagerV1,
                    ev.version,
                ) catch logOOM();
            } else if (std.mem.orderZ(u8, wp.FractionalScaleManagerV1.interface.name, ev.interface) == .eq) {
                ctx.fract_scale_manager = registry.bind(
                    ev.name,
                    wp.FractionalScaleManagerV1,
                    ev.version,
                ) catch logOOM();
            } else if (std.mem.orderZ(u8, wl.Output.interface.name, ev.interface) == .eq) {
                ctx.output.wl_name = ev.name;
                ctx.output.wl_output = registry.bind(
                    ev.name,
                    wl.Output,
                    ev.version,
                ) catch logOOM();

                std.debug.assert(ctx.output.wl_output != null);
                ctx.output.wl_output.?.setListener(*Output, Output.listener, ctx.output);
            }
        },
        .global_remove => {
            ctx.output.deinit();
        },
    }
}

pub fn logOOM() noreturn {
    std.process.fatal("Out of memory!", .{});
}
