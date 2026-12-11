const BgMode = @import("drifter").BgMode;
const std = @import("std");

const assert = std.debug.assert;
const log = std.log.scoped(.api);

pub const socket_path = "/tmp/drifter.sock";

pub const SortKind = enum {
    forward,
    reverse,
    shuffle,

    pub const default: @This() = .forward;
};

pub const Request = union(enum) {
    cli_create: u32,
    cli_goto: u32,
    cli_next,
    cli_prev,
    cli_update_path: []const u8,
    cli_update_mode: BgMode,
    exec_file: ExecFile,
    exec_dir: ExecDir,
    none,

    pub const ExecFile = struct {
        path: [:0]const u8,
        mode: BgMode,
    };

    pub const ExecDir = struct {
        path: [:0]const u8,
        mode: BgMode,
        sort: SortKind,
    };
};

pub fn parse(args: []const [:0]const u8, buf: []u8) Request {
    if (args.len <= 0) std.process.fatal("no arguments", .{});

    const cmd = args[0];
    if (std.mem.eql(u8, "cli", cmd)) return parseCli(args[1..], buf) catch .none;
    if (std.mem.eql(u8, "exec", cmd)) return parseExec(args[1..]) catch .none;

    log.err("invalid command, should be [cli|exec] instead of {s}", .{args[0]});
    return .none;
}

fn parseCli(args: []const [:0]const u8, buf: []u8) !Request {
    assert(args.len > 0);

    const cmd = args[0];
    if (std.mem.eql(u8, "next", cmd)) return .cli_next;
    if (std.mem.eql(u8, "prev", cmd)) return .cli_prev;
    if (std.mem.eql(u8, "create", cmd)) return .{ .cli_create = try std.fmt.parseInt(u32, args[1], 10) };
    if (std.mem.eql(u8, "goto", cmd)) return .{ .cli_goto = try std.fmt.parseInt(u32, args[1], 10) };
    if (std.mem.eql(u8, "update", cmd)) {
        std.debug.assert(args.len >= 3);

        if (std.mem.eql(u8, args[1], "--path")) {
            var fbs: std.heap.FixedBufferAllocator = .init(buf);
            const alloc = fbs.allocator();

            return .{ .cli_update_path = try std.mem.join(alloc, " ", args[2..]) };
        }

        if (std.mem.eql(u8, args[1], "--mode"))
            return .{ .cli_update_mode = std.meta.stringToEnum(BgMode, args[2]) orelse return error.InvalidBgMode };

        log.err("invalid update cli, should be [--path|--mode] instead of {s}", .{args[1]});
        return error.InvalidUpdateCli;
    }

    return error.InvalidRequestCli;
}

fn parseExec(args: []const [:0]const u8) !Request {
    assert(args.len > 0);

    if (std.mem.eql(u8, "--dir", args[0])) {
        assert(args.len > 1);
        return .{ .exec_dir = .{
            .path = args[1],
            .mode = if (args.len > 1) try stringToBgMode(args[2]) else BgMode.default,
            .sort = if (args.len > 2) blk: {
                if (std.mem.eql(u8, args[3], "--forward")) break :blk .forward;
                if (std.mem.eql(u8, args[3], "--reverse")) break :blk .reverse;
                if (std.mem.eql(u8, args[3], "--shuffle")) break :blk .shuffle;
                log.err("invalid SortType: {s}", .{args[3]});
                return error.InvalidSortType;
            } else SortKind.default,
        } };
    }

    return .{
        .exec_file = .{
            .path = args[0],
            .mode = if (args.len > 1) try stringToBgMode(args[1]) else BgMode.default,
        },
    };
}

fn requestToStr(req: Request, buf: []u8) ![]const u8 {
    switch (req) {
        .cli_create => |idx| return try std.fmt.bufPrint(buf, "cli create {d}", .{idx}),
        .cli_goto => |idx| return try std.fmt.bufPrint(buf, "cli goto {d}", .{idx}),
        .cli_next => return "cli next",
        .cli_prev => return "cli prev",
        .cli_update_path => |path| return try std.fmt.bufPrint(buf, "cli update --path {s}", .{path}),
        .cli_update_mode => |mode| return try std.fmt.bufPrint(buf, "cli update --mode {s}", .{@tagName(mode)}),
        else => std.process.fatal("invalid request", .{}),
    }

    return error.InvalidRequest;
}

pub fn call(io: std.Io, req: Request) !void {
    var txt_buf: [1024]u8 = undefined;
    const txt = try requestToStr(req, &txt_buf);
    log.info("request: {s}", .{txt});

    const addr: std.Io.net.UnixAddress = try .init(socket_path);
    const stream = try addr.connect(io);
    defer stream.close(io);

    var stream_buf: [1024]u8 = undefined;
    var stream_writer = stream.writer(io, &stream_buf);
    var writer = &stream_writer.interface;
    try writer.writeAll(txt);
    try writer.flush();
}

fn stringToBgMode(s: []const u8) !BgMode {
    if (std.mem.eql(u8, s, "--center")) return .center;
    if (std.mem.eql(u8, s, "--fit")) return .fit;
    if (std.mem.eql(u8, s, "--fill")) return .fill;
    if (std.mem.eql(u8, s, "--tile")) return .tile;
    if (std.mem.eql(u8, s, "--stretch")) return .stretch;
    log.err("invalid BgMode: {s}", .{s});
    return error.InvalidBgMode;
}
