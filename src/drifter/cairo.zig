const std = @import("std");
const c = @import("c");

pub const Cairo = struct {
    data: ?*c.cairo_t,

    pub fn create(alloc: std.mem.Allocator, surface: *Surface) *@This() {
        const self = alloc.create(@This()) catch logOOM();
        self.* = .{ .data = c.cairo_create(surface.data) };
        return self;
    }

    pub fn save(self: *@This()) void {
        c.cairo_save(self.data);
    }

    pub fn restore(self: *@This()) void {
        c.cairo_restore(self.data);
    }

    pub fn scale(self: *@This(), width: f64, height: f64) void {
        c.cairo_scale(self.data, width, height);
    }

    pub fn paint(self: *@This()) void {
        c.cairo_paint(self.data);
    }

    pub fn destroy(self: *@This()) void {
        c.cairo_destroy(self.data);
    }

    pub fn setSource(self: *@This(), pattern: *Pattern) void {
        c.cairo_set_source(self.data, pattern.data);
    }

    pub fn setSourceSurface(self: *@This(), surface: *Surface, x: f64, y: f64) void {
        c.cairo_set_source_surface(self.data, surface.data, x, y);
    }
};

pub const Surface = struct {
    data: ?*c.cairo_surface_t,

    pub const CairoFormat = enum(c_int) {
        invalid = -1,
        argb32 = 0,
        rgb24 = 1,
        a8 = 2,
        a1 = 3,
        rgb16_565 = 4,
        rgb30 = 5,
        rgb96f = 6,
        rgba128f = 7,
    };

    pub const CairoStatus = enum(c_int) {
        success = 0,
        no_memory = 1,
        invalid_restore = 2,
        invalid_pop_group = 3,
        no_current_point = 4,
        invalid_matrix = 5,
        invalid_status = 6,
        null_pointer = 7,
        invalid_string = 8,
        invalid_path_data = 9,
        read_error = 10,
        write_error = 11,
        surface_finished = 12,
        surface_type_mismatch = 13,
        pattern_type_mismatch = 14,
        invalid_content = 15,
        invalid_format = 16,
        invalid_visual = 17,
        file_not_found = 18,
        invalid_dash = 19,
        invalid_dsc_comment = 20,
        invalid_index = 21,
        clip_not_representable = 22,
        temp_file_error = 23,
        invalid_stride = 24,
        font_type_mismatch = 25,
        user_font_immutable = 26,
        user_font_error = 27,
        negative_count = 28,
        invalid_clusters = 29,
        invalid_slant = 30,
        invalid_weight = 31,
        invalid_size = 32,
        user_font_not_implemented = 33,
        device_type_mismatch = 34,
        device_error = 35,
        invalid_mesh_construction = 36,
        device_finished = 37,
        jbig2_global_missing = 38,
        png_error = 39,
        freetype_error = 40,
        win32_gdi_error = 41,
        tag_error = 42,
        dwrite_error = 43,
        svg_font_error = 44,
        last_status = 45,
    };

    pub const SurfaceError = error{
        NoMemory,
        InvalidRestore,
        InvalidPopGroup,
        NoCurrentPoint,
        InvalidMatrix,
        InvalidStatus,
        NullPointer,
        InvalidString,
        InvalidPathData,
        ReadError,
        WriteError,
        SurfaceFinished,
        SurfaceTypeMismatch,
        PatternTypeMismatch,
        InvalidContent,
        InvalidFormat,
        InvalidVisual,
        FileNotFound,
        InvalidDash,
        InvalidDscComment,
        InvalidIndex,
        ClipNotRepresentable,
        TempFileError,
        InvalidStride,
        FontTypeMismatch,
        UserFontImmutable,
        UserFontError,
        NegativeCount,
        InvalidClusters,
        InvalidSlant,
        InvalidWeight,
        InvalidSize,
        UserFontNotImplemented,
        DeviceTypeMismatch,
        DeviceError,
        InvalidMeshConstruction,
        DeviceFinished,
        Jbig2GlobalMissing,
        PngError,
        FreetypeError,
        Win32GdiError,
        TagError,
        DwriteError,
        SvgFontError,
        None,
    };

    pub fn status(self: *@This()) CairoStatus {
        return @fromBackingInt(@intCast(c.cairo_surface_status(self.data)));
    }

    pub fn err(self: *@This()) SurfaceError {
        return switch (self.status()) {
            .no_memory => SurfaceError.NoMemory,
            .invalid_restore => SurfaceError.InvalidRestore,
            .invalid_pop_group => SurfaceError.InvalidPopGroup,
            .no_current_point => SurfaceError.NoCurrentPoint,
            .invalid_matrix => SurfaceError.InvalidMatrix,
            .invalid_status => SurfaceError.InvalidStatus,
            .null_pointer => SurfaceError.NullPointer,
            .invalid_string => SurfaceError.InvalidString,
            .invalid_path_data => SurfaceError.InvalidPathData,
            .read_error => SurfaceError.ReadError,
            .write_error => SurfaceError.WriteError,
            .surface_finished => SurfaceError.SurfaceFinished,
            .surface_type_mismatch => SurfaceError.SurfaceTypeMismatch,
            .pattern_type_mismatch => SurfaceError.PatternTypeMismatch,
            .invalid_content => SurfaceError.InvalidContent,
            .invalid_format => SurfaceError.InvalidFormat,
            .invalid_visual => SurfaceError.InvalidVisual,
            .file_not_found => SurfaceError.FileNotFound,
            .invalid_dash => SurfaceError.InvalidDash,
            .invalid_dsc_comment => SurfaceError.InvalidDscComment,
            .invalid_index => SurfaceError.InvalidIndex,
            .clip_not_representable => SurfaceError.ClipNotRepresentable,
            .temp_file_error => SurfaceError.TempFileError,
            .invalid_stride => SurfaceError.InvalidStride,
            .font_type_mismatch => SurfaceError.FontTypeMismatch,
            .user_font_immutable => SurfaceError.UserFontImmutable,
            .user_font_error => SurfaceError.UserFontError,
            .negative_count => SurfaceError.NegativeCount,
            .invalid_clusters => SurfaceError.InvalidClusters,
            .invalid_slant => SurfaceError.InvalidSlant,
            .invalid_weight => SurfaceError.InvalidWeight,
            .invalid_size => SurfaceError.InvalidSize,
            .user_font_not_implemented => SurfaceError.UserFontNotImplemented,
            .device_type_mismatch => SurfaceError.DeviceTypeMismatch,
            .device_error => SurfaceError.DeviceError,
            .invalid_mesh_construction => SurfaceError.InvalidMeshConstruction,
            .device_finished => SurfaceError.DeviceFinished,
            .jbig2_global_missing => SurfaceError.Jbig2GlobalMissing,
            .png_error => SurfaceError.PngError,
            .freetype_error => SurfaceError.FreetypeError,
            .win32_gdi_error => SurfaceError.Win32GdiError,
            .tag_error => SurfaceError.TagError,
            .dwrite_error => SurfaceError.DwriteError,
            .svg_font_error => SurfaceError.SvgFontError,
            else => SurfaceError.None,
        };
    }

    pub fn createForData(
        alloc: std.mem.Allocator,
        data: []align(std.heap.page_size_min) u8,
        format: CairoFormat,
        width: i32,
        height: i32,
        stride: i32,
    ) *@This() {
        const self = alloc.create(@This()) catch logOOM();
        self.* = .{ .data = c.cairo_image_surface_create_for_data(
            @ptrCast(data),
            @backingInt(format),
            @intCast(width),
            @intCast(height),
            @intCast(stride),
        ) };
        return self;
    }

    pub fn createFromPng(alloc: std.mem.Allocator, path: [:0]const u8) *@This() {
        const self = alloc.create(@This()) catch logOOM();
        self.* = .{ .data = c.cairo_image_surface_create_from_png(path) };
        return self;
    }

    pub fn getWidth(self: *@This()) i32 {
        return c.cairo_image_surface_get_width(self.data);
    }

    pub fn getHeight(self: *@This()) i32 {
        return c.cairo_image_surface_get_height(self.data);
    }

    pub fn destroy(self: *@This()) void {
        c.cairo_surface_destroy(self.data);
    }
};

pub const Pattern = struct {
    data: ?*c.cairo_pattern_t,

    pub fn createForSurface(alloc: std.mem.Allocator, surface: *Surface) *@This() {
        const self = alloc.create(@This()) catch logOOM();
        self.* = .{ .data = c.cairo_pattern_create_for_surface(surface.data) };
        return self;
    }

    pub fn destroy(self: *@This(), alloc: std.mem.Allocator) void {
        c.cairo_pattern_destroy(self.data);
        alloc.destroy(self);
    }

    pub fn setExtend(self: *@This(), extend: CairoExtend) void {
        c.cairo_pattern_set_extend(self.data, @backingInt(extend));
    }

    pub const CairoExtend = enum(c_uint) {
        none = 0,
        repeat = 1,
        reflect = 2,
        pad = 3,
    };
};

fn logOOM() noreturn {
    std.process.fatal("Out of memory!", .{});
}
