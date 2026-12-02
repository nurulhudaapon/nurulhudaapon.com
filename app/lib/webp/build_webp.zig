const std = @import("std");

/// Google's libwebp encoder as a Zig module, without the SIMD variants.
pub fn addWebp(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode) *std.Build.Module {
    const upstream = b.dependency("libwebp", .{});
    const c = b.addLibrary(.{
        .name = "webp",
        .linkage = .static,
        .root_module = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true }),
    });
    c.root_module.addIncludePath(upstream.path(""));
    for (sources) |s| c.root_module.addCSourceFiles(.{ .root = upstream.path(s.dir), .files = s.files, .flags = &.{"-std=c11"} });

    const mod = b.createModule(.{
        .root_source_file = b.path("app/lib/webp/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    mod.linkLibrary(c);
    return mod;
}

const sources = [_]struct { dir: []const u8, files: []const []const u8 }{
    .{ .dir = "src/enc", .files = &.{
        "alpha_enc.c",          "analysis_enc.c",       "backward_references_cost_enc.c", "backward_references_enc.c",
        "config_enc.c",         "cost_enc.c",           "filter_enc.c",                   "frame_enc.c",
        "histogram_enc.c",      "iterator_enc.c",       "near_lossless_enc.c",            "picture_csp_enc.c",
        "picture_enc.c",        "picture_psnr_enc.c",   "picture_rescale_enc.c",          "picture_tools_enc.c",
        "predictor_enc.c",      "quant_enc.c",          "syntax_enc.c",                   "token_enc.c",
        "tree_enc.c",           "vp8l_enc.c",           "webp_enc.c",
    } },
    .{ .dir = "src/dsp", .files = &.{
        "alpha_processing.c", "cost.c",     "cpu.c",   "dec.c",          "dec_clip_tables.c", "enc.c", "filters.c",
        "lossless.c",         "lossless_enc.c", "rescaler.c", "ssim.c", "upsampling.c",      "yuv.c",
    } },
    .{ .dir = "src/utils", .files = &.{
        "bit_reader_utils.c", "bit_writer_utils.c", "color_cache_utils.c",     "filters_utils.c",    "huffman_encode_utils.c",
        "huffman_utils.c",    "palette.c",          "quant_levels_dec_utils.c", "quant_levels_utils.c", "random_utils.c",
        "rescaler_utils.c",   "thread_utils.c",     "utils.c",
    } },
    .{ .dir = "sharpyuv", .files = &.{ "sharpyuv.c", "sharpyuv_cpu.c", "sharpyuv_csp.c", "sharpyuv_dsp.c", "sharpyuv_gamma.c" } },
};
