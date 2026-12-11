const drifter_api = @import("drifter-api");
const drifter = @import("drifter");
const std = @import("std");
const wayland = @import("wayland");
const wl = wayland.client.wl;

const assert = std.debug.assert;
const log = std.log.scoped(.server);

alloc: std.mem.Allocator,
display: *wl.Display,
drifter_context: *drifter.Context,
need_redraw: bool,
run_options: RunOptions,
should_quit: bool,

pub const InitOptions = struct {
    mode: drifter.BgMode,
    sort: drifter_api.SortKind,
};

pub const RunOptions = union(enum) {
    file: File,
    dir: Dir,

    pub const File = struct {
        path: [:0]const u8,
        mode: drifter.BgMode,
    };

    pub const Dir = struct {
        path: [:0]const u8,
        mode: drifter.BgMode,
        sort: drifter_api.SortKind,
        current: usize = 0,
        img_idxes: std.ArrayList(u32) = .empty,
        img_paths: std.ArrayList([:0]const u8) = .empty,
        img_surfs: std.ArrayList(?*drifter.Surface) = .empty,

        pub fn getImagePathAt(self: *@This(), idx: usize) [:0]const u8 {
            const index = self.img_idxes.items[idx % self.img_idxes.items.len];
            return self.img_paths.items[index];
        }
    };
};

pub fn init(alloc: std.mem.Allocator, opts: RunOptions) !*@This() {
    const self = alloc.create(@This()) catch logOOM();
    self.* = .{
        .alloc = alloc,
        .display = undefined,
        .drifter_context = .init(alloc),
        .need_redraw = true,
        .run_options = opts,
        .should_quit = false,
    };

    self.display = try wl.Display.connect(null);
    if (self.display.roundtrip() != .SUCCESS) std.process.fatal("failed to roundtrip", .{});

    try drifter.setup(self.display, self.drifter_context);

    return self;
}

pub fn deinit(self: *@This()) void {
    const alloc = self.alloc;
    switch (self.run_options) {
        .dir => {
            var dir = self.run_options.dir;
            for (dir.img_surfs.items) |surf| if (surf) |s| s.destroy();
            dir.img_surfs.deinit(alloc);
            dir.img_idxes.deinit(alloc);
            dir.img_paths.deinit(alloc);
        },
        else => {},
    }
    self.display.disconnect();
    alloc.destroy(self);
}

fn load(self: *@This(), io: std.Io, run_dir: *RunOptions.Dir) !void {
    const path = run_dir.path;
    if (path.len == 0 or !std.fs.path.isAbsolute(path)) return error.PathNotAbsolute;
    var dir: std.Io.Dir = try .openDirAbsolute(io, path, .{ .iterate = true });
    defer dir.close(io);

    run_dir.img_paths.clearRetainingCapacity();
    run_dir.img_idxes.clearRetainingCapacity();
    run_dir.img_surfs.clearRetainingCapacity();

    var walker = dir.iterate();
    var i: u32 = 0;
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;

        const extention = std.fs.path.extension(entry.name);
        if (!std.mem.eql(u8, ".png", extention)) continue;

        const img_path = try std.fs.path.joinZ(self.alloc, &.{ path, entry.name });
        try run_dir.img_paths.append(self.alloc, img_path);
        try run_dir.img_idxes.append(self.alloc, i);
        try run_dir.img_surfs.append(self.alloc, null);

        i += 1;
    }

    switch (run_dir.sort) {
        .forward => {},
        .reverse => std.mem.reverse(u32, run_dir.img_idxes.items),
        .shuffle => {
            const random = (std.Random.IoSource{ .io = io }).interface();
            random.shuffle(u32, run_dir.img_idxes.items);
        },
    }
}

fn getCurrentImagePath(self: *@This()) [:0]const u8 {
    return switch (self.run_options) {
        .file => |file| file.path,
        .dir => |*dir| dir.getImagePathAt(dir.current),
    };
}

fn getCurrentSurface(self: *@This()) ?*drifter.Surface {
    return switch (self.run_options) {
        .file => drifter.createSurface(self.alloc, self.getCurrentImagePath()) catch null,
        .dir => |dir| blk: {
            assert(dir.img_surfs.items.len > 0);
            if (dir.img_surfs.items[dir.current] == null) {
                dir.img_surfs.items[dir.current] =
                    drifter.createSurface(self.alloc, self.getCurrentImagePath()) catch null;
            }
            break :blk dir.img_surfs.items[dir.current];
        },
    };
}

pub fn run(self: *@This(), io: std.Io) !void {
    switch (self.run_options) {
        .file => |file| try self.runFile(file),
        .dir => |*dir| try self.runDir(io, dir),
    }
}

fn runFile(self: *@This(), file: RunOptions.File) !void {
    while (!self.should_quit) {
        if (self.need_redraw) {
            self.need_redraw = false;
            try drifter.setWallpaper(self.alloc, self.drifter_context, .{
                .mode = file.mode,
                .surf = self.getCurrentSurface(),
            });
            _ = self.display.flush();
        }
    }
}

fn runDir(self: *@This(), io: std.Io, dir: *RunOptions.Dir) !void {
    try self.load(io, dir);

    _ = std.Io.Dir.deleteFileAbsolute(io, drifter_api.socket_path) catch {};

    const addr: std.Io.net.UnixAddress = try .init(drifter_api.socket_path);
    var server = try addr.listen(io, .{});
    errdefer server.deinit(io);

    while (!self.should_quit) {
        if (dir.img_paths.items.len == 0) continue;
        if (self.need_redraw) {
            self.need_redraw = false;

            drifter.setWallpaper(self.alloc, self.drifter_context, .{
                .mode = dir.mode,
                .surf = self.getCurrentSurface(),
            }) catch |err| {
                log.err("could not set wallpaper {s}: {}", .{ self.run_options.file.path, err });
                continue;
            };

            _ = self.display.flush();
        }

        self.listen(io, &server, &self.run_options.dir) catch |err|
            log.err("could not listen on socket {s}: {}", .{ drifter_api.socket_path, err });
    }
}

fn listen(
    self: *@This(),
    io: std.Io,
    server: *std.Io.net.Server,
    dir: *RunOptions.Dir,
) !void {
    const conn = try server.accept(io);
    defer conn.close(io);

    self.handle(io, conn, dir);
}

fn handle(
    self: *@This(),
    io: std.Io,
    stream: std.Io.net.Stream,
    dir: *RunOptions.Dir,
) void {
    var stream_buffer: [1024]u8 = undefined;
    var stream_reader = stream.reader(io, &stream_buffer);
    var reader = &stream_reader.interface;

    const raw = reader.allocRemaining(self.alloc, .unlimited) catch logOOM();
    defer self.alloc.free(raw);

    const content = std.mem.trimEnd(u8, raw[0..raw.len], "\r\n");
    log.debug("request: {s}", .{content});

    var buf: [1024]u8 = undefined;
    const req = self.parseRequest(content, &buf);

    switch (req) {
        .cli_goto => |idx| {
            if (dir.img_paths.items.len == 0) return;
            dir.current = @as(usize, @intCast(idx % @as(u32, @intCast(dir.img_paths.items.len))));
            self.need_redraw = true;
        },
        .cli_create => |idx| {
            if (dir.img_paths.items.len <= 0) return;

            const offset = idx % dir.img_surfs.items.len;
            dir.img_surfs.items[offset] = drifter.createSurface(
                self.alloc,
                dir.getImagePathAt(offset),
            ) catch |err| {
                log.warn("could not create surface at index={d}: {}", .{ offset, err });
                return;
            };
        },
        .cli_next => {
            if (dir.img_paths.items.len <= 0) return;
            dir.current += 1;
            if (dir.current > dir.img_paths.items.len - 1) dir.current = 0;
            self.need_redraw = true;
        },
        .cli_prev => {
            if (dir.img_paths.items.len <= 0) return;
            if (dir.current == 0) {
                dir.current = dir.img_paths.items.len - 1;
            } else {
                dir.current -= 1;
            }
            self.need_redraw = true;
        },
        .cli_update_path => |path| {
            const c_path = self.alloc.dupeSentinel(u8, path, 0) catch logOOM();
            const tmp = dir.path;
            dir.path = c_path;
            self.load(io, dir) catch |err| {
                log.err("could not load images from path {s}: {}", .{ c_path, err });
                dir.path = tmp;
                return;
            };
            self.need_redraw = true;
        },
        .cli_update_mode => |mode| {
            dir.mode = mode;
            self.need_redraw = true;
        },
        else => {},
    }
}

fn parseRequest(self: *@This(), content: []const u8, buf: []u8) drifter_api.Request {
    var split = std.mem.splitAny(u8, content, " ");

    var args: std.ArrayList([:0]const u8) = .empty;
    defer args.deinit(self.alloc);

    while (split.next()) |token| {
        const arg = self.alloc.dupeSentinel(u8, token, 0) catch logOOM();
        args.append(self.alloc, arg) catch logOOM();
    }

    return drifter_api.parse(args.items, buf);
}

fn logOOM() noreturn {
    std.process.fatal("Out of memory!", .{});
}
