const drifter_api = @import("drifter-api");
const globals = @import("globals.zig");
const std = @import("std");
const wayland = @import("wayland");
const wl = wayland.client.wl;
const ext = wayland.client.ext;

alloc: std.mem.Allocator,
r_path: [:0]const u8,
cursor: u32,
ws_mgr: ?*ext.WorkspaceManagerV1,
workspaces: std.ArrayList(*ext.WorkspaceHandleV1),
active: std.ArrayList(bool),

pub fn init(alloc: std.mem.Allocator) *@This() {
    const self = alloc.create(@This()) catch std.process.fatal("Out of memory!", .{});
    self.* = .{
        .alloc = alloc,
        .r_path = "",
        .cursor = 0,
        .ws_mgr = null,
        .workspaces = .empty,
        .active = .empty,
    };
    return self;
}

pub fn deinit(self: *@This()) void {
    const alloc = self.alloc;
    if (self.ws_mgr) |wsm| wsm.destroy();
    self.workspaces.deinit(alloc);
    alloc.destroy(self);
}

pub fn registryListener(registry: *wl.Registry, event: wl.Registry.Event, ctx: *@This()) void {
    switch (event) {
        .global => |e| {
            if (std.mem.orderZ(u8, e.interface, ext.WorkspaceManagerV1.interface.name) == .eq) {
                ctx.ws_mgr = registry.bind(
                    e.name,
                    ext.WorkspaceManagerV1,
                    e.version,
                ) catch return;
                ctx.ws_mgr.?.setListener(*@This(), managerListener, ctx);
            }
        },
        .global_remove => {},
    }
}

fn managerListener(_: *ext.WorkspaceManagerV1, event: ext.WorkspaceManagerV1.Event, ctx: *@This()) void {
    switch (event) {
        .workspace => |w| {
            w.workspace.setListener(*@This(), workspaceListener, ctx);

            ctx.workspaces.append(ctx.alloc, w.workspace) catch return;
            ctx.active.append(ctx.alloc, false) catch return;

            const idx = @as(u32, @intCast(ctx.workspaces.items.len - 1));
            drifter_api.call(globals.io, .{ .cli_create = idx }) catch |err| {
                std.log.err("could not create at {d}: {}", .{ idx, err });
                return;
            };
        },
        .done => {
            var target: ?u32 = null;
            for (ctx.active.items, 0..ctx.active.items.len) |active, i| {
                if (!active) continue;

                target = @intCast(i);
                break;
            }

            const idx = if (target != null) target.? else return;
            std.log.debug("target: {d}", .{target.?});
            ctx.cursor = if (ctx.cursor != idx) idx else return;

            drifter_api.call(globals.io, .{ .cli_goto = idx }) catch return;
        },
        .finished => {},
        else => {},
    }
}

fn workspaceListener(handle: *ext.WorkspaceHandleV1, event: ext.WorkspaceHandleV1.Event, ctx: *@This()) void {
    switch (event) {
        .state => |obj| {
            const idx: u32 = blk: {
                const workspaces = ctx.workspaces.items;
                for (workspaces, 0..workspaces.len) |hdl, i| if (hdl == handle) break :blk @intCast(i);
                return;
            };

            ctx.active.items[idx] = obj.state.active;
        },
        .removed => {
            for (ctx.workspaces.items, 0..) |item, i| {
                if (item == handle) {
                    _ = ctx.workspaces.orderedRemove(i);
                    _ = ctx.active.orderedRemove(i);
                    break;
                }
            }
        },
        else => {},
    }
}
