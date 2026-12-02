const std = @import("std");
const cairo = @import("cairo.zig");
const wayland = @import("wayland");
const wl = wayland.client.wl;

const linux = std.os.linux;

size: u32 = 0,
data: []align(std.heap.page_size_min) u8 = undefined,
buffer: ?*wl.Buffer = null,
surface: ?*cairo.Surface = null,
cairo_: ?*cairo.Cairo = null,

pub fn init(
    self: *@This(),
    alloc: std.mem.Allocator,
    shm: ?*wl.Shm,
    width: i32,
    height: i32,
    format: wl.Shm.Format,
) !void {
    std.debug.assert(width > 0);
    std.debug.assert(height > 0);
    const stride: i32 = width * 4;
    const size: u32 = @intCast(stride * height);

    const fd = try std.posix.memfd_create("drifter-wallpaper", 0);
    defer _ = linux.close(fd);
    _ = linux.ftruncate(fd, @intCast(size));

    self.size = size;
    self.data = try std.posix.mmap(
        null,
        self.size,
        .{ .READ = true, .WRITE = true },
        .{ .TYPE = .SHARED },
        fd,
        0,
    );
    errdefer std.posix.munmap(self.data);

    const pool = try shm.?.createPool(fd, @intCast(self.size));
    defer pool.destroy();

    self.buffer = try pool.createBuffer(0, width, height, stride, format);
    self.surface = .createForData(alloc, self.data, .rgb24, width, height, stride);
    std.debug.assert(self.surface != null);
    self.cairo_ = .create(alloc, self.surface.?);
}

pub fn deinit(self: *@This(), alloc: std.mem.Allocator) void {
    if (self.buffer) |b| b.destroy();
    if (self.cairo_) |cr| cr.destroy(alloc);
    if (self.surface) |s| s.destroy(alloc);
    std.posix.munmap(self.data);
    alloc.destroy(self);
}
