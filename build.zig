const std = @import("std");
const wayland = @import("wayland");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const mod_drifter = bModDrifter(b, target, optimize);
    const mod_drifter_api = bModDrifterApi(b, target, optimize, mod_drifter);
    const mod_drifter_server = bModDrifterServer(b, target, optimize, mod_drifter_api, mod_drifter);

    const scanner = createScanner(b, .main);
    const exe = b.addExecutable(.{
        .name = "drifter",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "drifter-api", .module = mod_drifter_api },
                .{ .name = "drifter-server", .module = mod_drifter_server },
                .{
                    .name = "wayland",
                    .module = b.createModule(.{ .root_source_file = scanner.result }),
                },
            },
        }),
    });
    exe.root_module.linkSystemLibrary("wayland-client", .{});

    b.installArtifact(exe);
    b.installArtifact(createExeDrifterClient(b, target, optimize, mod_drifter_api));

    const run_step = b.step("run", "Run the app");
    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);
    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();
}

fn bModDrifterApi(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.Optimize,
    drifter: *std.Build.Module,
) *std.Build.Module {
    return b.addModule("drifter-api", .{
        .root_source_file = b.path("src/drifter-api/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "drifter", .module = drifter },
        },
    });
}

fn bModDrifter(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.Optimize,
) *std.Build.Module {
    const translate_c = b.dependency("translate_c", .{});
    const Translator = @import("translate_c").Translator;
    const c_libs: Translator = .init(translate_c, .{
        .c_source_file = b.path("src/drifter/cairo.h"),
        .target = target,
        .optimize = optimize,
        .link_system_libs = &.{
            .{ .name = "cairo" },
        },
    });

    const scanner = createScanner(b, .drifter);
    return b.addModule("drifter", .{
        .root_source_file = b.path("src/drifter/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "c", .module = c_libs.mod },
            .{
                .name = "wayland",
                .module = b.createModule(.{ .root_source_file = scanner.result }),
            },
        },
    });
}

fn bModDrifterServer(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.Optimize,
    api: *std.Build.Module,
    drifter: *std.Build.Module,
) *std.Build.Module {
    const scanner = createScanner(b, .drifter_server);
    return b.addModule("drifter_server", .{
        .root_source_file = b.path("src/drifter-server/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "drifter-api", .module = api },
            .{ .name = "drifter", .module = drifter },
            .{
                .name = "wayland",
                .module = b.createModule(.{ .root_source_file = scanner.result }),
            },
        },
    });
}

fn createScanner(b: *std.Build, e: @EnumLiteral()) *wayland.Scanner {
    const scanner = wayland.Scanner.create(b, .{});
    switch (e) {
        .main => {
            scanner.addSystemProtocol("stable/xdg-shell/xdg-shell.xml");
            scanner.generate("xdg_wm_base", 7);
            return scanner;
        },
        .drifter => {
            scanner.addSystemProtocol("stable/xdg-shell/xdg-shell.xml");
            scanner.addSystemProtocol("stable/viewporter/viewporter.xml");
            scanner.addSystemProtocol("staging/single-pixel-buffer/single-pixel-buffer-v1.xml");
            scanner.addSystemProtocol("staging/fractional-scale/fractional-scale-v1.xml");
            scanner.addCustomProtocol(b.path("protocols/wlr-layer-shell-unstable-v1.xml"));
            scanner.generate("xdg_wm_base", 7);
            scanner.generate("wl_compositor", 5);
            scanner.generate("wl_shm", 1);
            scanner.generate("wl_output", 4);
            scanner.generate("zwlr_layer_shell_v1", 4);
            scanner.generate("wp_viewporter", 1);
            scanner.generate("wp_single_pixel_buffer_manager_v1", 1);
            scanner.generate("wp_fractional_scale_manager_v1", 1);
            return scanner;
        },
        .drifter_server, .drifter_client => {
            scanner.addSystemProtocol("stable/xdg-shell/xdg-shell.xml");
            scanner.addSystemProtocol("staging/ext-workspace/ext-workspace-v1.xml");
            scanner.generate("xdg_wm_base", 7);
            scanner.generate("ext_workspace_manager_v1", 1);
            return scanner;
        },
        else => std.process.fatal("invalid input: {s}", .{@tagName(e)}),
    }

    std.process.fatal("invalid input: {s}", .{@tagName(e)});
}

pub fn createExeDrifterClient(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.Optimize,
    api: *std.Build.Module,
) *std.Build.Step.Compile {
    const scanner = createScanner(b, .drifter_client);
    const exe = b.addExecutable(.{
        .name = "drifter-client",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/drifter-client/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "drifter-api", .module = api },
                .{
                    .name = "wayland",
                    .module = b.createModule(.{ .root_source_file = scanner.result }),
                },
            },
        }),
    });
    exe.root_module.linkSystemLibrary("wayland-client", .{});

    return exe;
}
