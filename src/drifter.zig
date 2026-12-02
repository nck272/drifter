const std = @import("std");
const cairo = @import("cairo.zig");

const pool_buffer = @import("pool-buffer.zig");

const wayland = @import("wayland");
const zwlr = wayland.client.zwlr;
const wl = wayland.client.wl;
const wp = wayland.client.wp;

var alloc_buf: [128]u8 = undefined;
var fix_buffer: std.heap.FixedBufferAllocator = .init(&alloc_buf);

const log = std.log.scoped(.drifter);

const FRACT_DENOM = 120;

pub const State = struct {
    should_quit: bool,
    output: *Output,

    display: ?*wl.Display,
    compositor: ?*wl.Compositor,
    shm: ?*wl.Shm,
    layer_shell: ?*zwlr.LayerShellV1,
    viewporter: ?*wp.Viewporter,
    single_pixel_buffer_manager: ?*wp.SinglePixelBufferManagerV1,
    fract_scale_manager: ?*wp.FractionalScaleManagerV1,

    pub fn init(alloc: std.mem.Allocator, cfg: Config) *@This() {
        const self = alloc.create(@This()) catch logOOM();
        self.* = .{
            .should_quit = false,
            .output = .init(alloc, self, cfg),
            .display = null,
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
};

pub const Config = struct {
    path: [:0]const u8,
    mode: BgMode,

    pub const BgMode = enum {
        stretch,
        fill,
        fit,
        center,
        tile,
        none,
    };

    pub const default: @This() = .{ .path = "", .mode = .none };
};

pub const Output = struct {
    wl_name: u32,
    wl_output: ?*wl.Output,
    state: *State,
    name: []const u8,
    identifier: []const u8,
    config: Config,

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
    dirty: bool,
    needs_ack: bool,
    buffer_width: u32,
    buffer_height: u32,

    pub fn init(alloc: std.mem.Allocator, state: *State, cfg: Config) *@This() {
        const self = alloc.create(@This()) catch logOOM();
        self.* = .{
            .alloc = fix_buffer.allocator(),
            .wl_name = 0,
            .wl_output = null,
            .state = state,
            .name = undefined,
            .identifier = undefined,
            .config = cfg,

            .surface = null,
            .layer_surface = null,
            .viewport = null,
            .fract_scale = null,

            .width = 0,
            .height = 0,
            .scale = 0,
            .pref_fract_scale = 0,
            .configure_serial = 0,
            .dirty = false,
            .needs_ack = false,
            .buffer_width = 0,
            .buffer_height = 0,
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

    pub fn listener(_: *wl.Output, event: wl.Output.Event, output: *Output) void {
        switch (event) {
            .done => {
                if (output.layer_surface == null) output.createLayerSurface();
            },
            .scale => |factor| {
                output.scale = factor.factor;
                if (output.width > 0 and output.height > 0) {
                    output.dirty = true;
                }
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
        self.surface = self.state.compositor.?.createSurface() catch logOOM();
        std.debug.assert(self.surface != null);

        const input_region = self.state.compositor.?.createRegion() catch logOOM();
        self.surface.?.setInputRegion(input_region);
        input_region.destroy();

        if (self.state.fract_scale_manager) |fcm| {
            self.fract_scale = fcm.getFractionalScale(self.surface.?) catch logOOM();
            std.debug.assert(self.fract_scale != null);
            self.fract_scale.?.setListener(*Output, fractScaleListener, self);
        }

        if (self.state.viewporter) |vpr| {
            if (self.state.fract_scale_manager != null) {
                self.viewport = vpr.getViewport(self.surface.?) catch logOOM();
            }
        }

        self.layer_surface = self.state.layer_shell.?.getLayerSurface(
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
        self.layer_surface.?.setListener(*Output, layerSurfaceListener, self);
        self.surface.?.commit();
    }

    fn fractScaleListener(
        _: *wp.FractionalScaleV1,
        event: wp.FractionalScaleV1.Event,
        output: *Output,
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
        output: *Output,
    ) void {
        switch (event) {
            .configure => |conf| {
                output.width = conf.width;
                output.height = conf.height;
                output.dirty = true;
                output.configure_serial = conf.serial;
                output.needs_ack = true;
            },
            .closed => {
                log.debug("destroying output {s} ({s})", .{
                    output.name,
                    output.identifier,
                });
                output.deinit();
            },
        }
    }
};

pub fn start(alloc: std.mem.Allocator, cfg: Config) !void {
    const display = try wl.Display.connect(null);
    defer display.disconnect();

    const state = State.init(alloc, cfg);

    const registry = try display.getRegistry();
    registry.setListener(*State, registryListener, state);

    if (display.roundtrip() != .SUCCESS) std.process.fatal("Roundtrip failed.", .{});

    while (display.dispatch() == .SUCCESS and !state.should_quit) {
        const out = state.output;

        if (out.needs_ack) {
            out.needs_ack = false;
            std.debug.assert(out.layer_surface != null);
            out.layer_surface.?.ackConfigure(out.configure_serial);
        }

        if (out.width > 0 and out.height > 0) {
            const surface = loadBackgroundImage(out.alloc, out.config.path);
            if (surface == null) {
                log.err("failed to load image: {s}", .{out.config.path});
                return;
            }
            std.debug.assert(surface != null);
            errdefer surface.?.destroy();

            renderFrame(out.alloc, out, surface);
        }
    }
}

pub fn registryListener(
    registry: *wl.Registry,
    event: wl.Registry.Event,
    state: *State,
) void {
    switch (event) {
        .global => |ev| {
            const name = ev.name;
            const iface = ev.interface;
            const ver = ev.version;

            if (std.mem.orderZ(u8, wl.Compositor.interface.name, iface) == .eq) {
                state.compositor = registry.bind(name, wl.Compositor, ver) catch logOOM();
            } else if (std.mem.orderZ(u8, wl.Shm.interface.name, iface) == .eq) {
                state.shm = registry.bind(name, wl.Shm, ver) catch logOOM();
            } else if (std.mem.orderZ(u8, zwlr.LayerShellV1.interface.name, iface) == .eq) {
                state.layer_shell = registry.bind(name, zwlr.LayerShellV1, ver) catch logOOM();
            } else if (std.mem.orderZ(u8, wp.Viewporter.interface.name, iface) == .eq) {
                state.viewporter = registry.bind(name, wp.Viewporter, ver) catch logOOM();
            } else if (std.mem.orderZ(u8, wp.SinglePixelBufferManagerV1.interface.name, iface) == .eq) {
                state.single_pixel_buffer_manager = registry.bind(
                    name,
                    wp.SinglePixelBufferManagerV1,
                    ver,
                ) catch logOOM();
            } else if (std.mem.orderZ(u8, wp.FractionalScaleManagerV1.interface.name, iface) == .eq) {
                state.fract_scale_manager = registry.bind(name, wp.FractionalScaleManagerV1, ver) catch logOOM();
            } else if (std.mem.orderZ(u8, wl.Output.interface.name, iface) == .eq) {
                state.output.wl_name = name;
                state.output.wl_output = registry.bind(ev.name, wl.Output, ev.version) catch logOOM();
                std.debug.assert(state.output.wl_output != null);
                state.output.wl_output.?.setListener(*Output, Output.listener, state.output);
            }
        },
        .global_remove => {
            state.output.deinit();
        },
    }
}

fn loadBackgroundImage(alloc: std.mem.Allocator, path: [:0]const u8) ?*cairo.Surface {
    const image: *cairo.Surface = .createFromPng(alloc, path);
    errdefer image.destroy(alloc);

    const status = image.status();
    if (status != .success) {
        log.err("failed to read background image: {s}", .{@tagName(status)});
        return null;
    }

    return image;
}

fn renderFrame(alloc: std.mem.Allocator, out: *Output, surface: ?*cairo.Surface) void {
    var buffer_width: u32 = 0;
    var buffer_height: u32 = 0;
    getBufferSize(out, &buffer_width, &buffer_height);

    var buf: ?*wl.Buffer = null;
    defer if (buf) |b| b.destroy();
    if (buffer_width != out.buffer_width or buffer_height != out.buffer_height) {
        buf = drawBuffer(
            alloc,
            out,
            surface,
            buffer_width,
            buffer_height,
        );
        if (buf == null) return;

        std.debug.assert(out.surface != null);
        out.surface.?.attach(buf, 0, 0);
        out.surface.?.damageBuffer(0, 0, @intCast(buffer_width), @intCast(buffer_height));

        out.buffer_width = buffer_width;
        out.buffer_height = buffer_height;
    }

    if (out.viewport) |vp| {
        vp.setDestination(@intCast(out.width), @intCast(out.height));
    } else {
        out.surface.?.setBufferScale(out.scale);
    }

    out.surface.?.commit();
}

fn renderBackgroundImage(
    alloc: std.mem.Allocator,
    cairo_: *cairo.Cairo,
    image: *cairo.Surface,
    mode: Config.BgMode,
    buffer_width: u32,
    buffer_height: u32,
) void {
    const iw: f64 = @floatFromInt(image.getWidth());
    const ih: f64 = @floatFromInt(image.getHeight());
    const bw: f64 = @floatFromInt(buffer_width);
    const bh: f64 = @floatFromInt(buffer_height);

    switch (mode) {
        .stretch => {
            cairo_.save();
            cairo_.scale(bw / iw, bh / ih);
            cairo_.setSourceSurface(image, 0, 0);
        },
        .fill => {
            const window_ratio: f64 = bw / bh;
            const bg_ratio: f64 = iw / ih;

            if (window_ratio > bg_ratio) {
                const scale: f64 = bw / iw;
                cairo_.scale(scale, scale);
                cairo_.setSourceSurface(image, 0, bh / 2 / scale - ih / 2);
            } else {
                const scale: f64 = bh / ih;
                cairo_.scale(scale, scale);
                cairo_.setSourceSurface(image, bw / 2 / scale - iw / 2, 0);
            }
        },
        .fit => {
            const window_ratio: f64 = bw / bh;
            const bg_ratio: f64 = iw / ih;

            if (window_ratio > bg_ratio) {
                const scale: f64 = bh / ih;
                cairo_.scale(scale, scale);
                cairo_.setSourceSurface(image, bw / 2 / scale - iw / 2, 0);
            } else {
                const scale: f64 = bw / iw;
                cairo_.scale(scale, scale);
                cairo_.setSourceSurface(image, 0, bh / 2 / scale - ih / 2);
            }
        },
        .center => {
            cairo_.setSourceSurface(image, bw / 2 - iw / 2, bh / 2 - ih / 2);
        },
        .tile => {
            const pattern: *cairo.Pattern = .createForSurface(alloc, image);
            pattern.setExtend(.repeat);
            cairo_.setSource(pattern);
            pattern.destroy(alloc);
        },
        else => {},
    }
    cairo_.paint();
    cairo_.restore();
}

pub fn getBufferSize(out: *Output, buffer_width: *u32, buffer_height: *u32) void {
    if (out.pref_fract_scale > 0 and out.state.viewporter != null) {
        buffer_width.* = (out.width * out.pref_fract_scale + FRACT_DENOM / 2) / FRACT_DENOM;
        buffer_height.* = (out.height * out.pref_fract_scale + FRACT_DENOM / 2) / FRACT_DENOM;
    } else {
        buffer_width.* = out.width * @as(u32, @intCast(out.scale));
        buffer_height.* = out.height * @as(u32, @intCast(out.scale));
    }
}

fn drawBuffer(
    alloc: std.mem.Allocator,
    out: *Output,
    surface: ?*cairo.Surface,
    buffer_width: u32,
    buffer_height: u32,
) ?*wl.Buffer {
    const pool_buf = alloc.create(pool_buffer) catch logOOM();
    pool_buf.init(
        alloc,
        out.state.shm,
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

    if (surface) |sf| renderBackgroundImage(alloc, cairo_.?, sf, out.config.mode, buffer_width, buffer_height);

    const wl_buff: ?*wl.Buffer = pool_buf.buffer;
    pool_buf.buffer = null;

    return wl_buff;
}

pub fn logOOM() noreturn {
    std.process.fatal("Out of memory!", .{});
}
