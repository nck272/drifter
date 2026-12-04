const std = @import("std");

const wayland = @import("wayland");
const zwlr = wayland.client.zwlr;
const wl = wayland.client.wl;
const wp = wayland.client.wp;

pub const Surface = @import("cairo.zig").Surface;

pub const Context = @import("Context.zig");
pub const BgMode = Context.BgMode;

const drifter = @import("drifter.zig");
pub const setup = drifter.setup;
pub const render = drifter.render;
