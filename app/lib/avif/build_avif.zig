const std = @import("std");

/// libavif with libaom's AV1 encoder: generic C (no SIMD), single-threaded, 8-bit.
pub fn addAvif(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode) *std.Build.Module {
    const aom = b.dependency("libaom", .{}).path("");
    const avif = b.dependency("libavif", .{}).path("");
    const flags: []const []const u8 = &.{ "-std=c11", "-fno-sanitize=undefined" };

    var cfg: std.ArrayList(u8) = .empty;
    cfg.appendSlice(b.allocator, "#ifndef AOM_CONFIG_H_\n#define AOM_CONFIG_H_\n") catch @panic("OOM");
    for (config) |v| cfg.print(b.allocator, "#define {s} {d}\n", .{ v[0], v[1] }) catch @panic("OOM");
    cfg.appendSlice(b.allocator, "#endif\n") catch @panic("OOM");
    const cfg_h = b.addWriteFiles().add("aom_config.h", cfg.items);

    // The rtcd headers map each DSP function to its C version; libaom generates them with perl.
    const gen = b.addWriteFiles();
    _ = gen.addCopyFile(cfg_h, "config/aom_config.h");
    for ([_][3][]const u8{
        .{ "aom_dsp_rtcd", "aom_dsp/aom_dsp_rtcd_defs.pl", "aom_dsp_rtcd.h" },
        .{ "aom_scale_rtcd", "aom_scale/aom_scale_rtcd.pl", "aom_scale_rtcd.h" },
        .{ "av1_rtcd", "av1/common/av1_rtcd_defs.pl", "av1_rtcd.h" },
    }) |r| {
        const run = b.addSystemCommand(&.{"perl"});
        run.addFileArg(aom.path(b, "cmake/rtcd.pl"));
        run.addArgs(&.{ "--arch=generic", b.fmt("--sym={s}", .{r[0]}) });
        run.addPrefixedFileArg("--config=", cfg_h);
        run.addFileArg(aom.path(b, r[1]));
        _ = gen.addCopyFile(run.captureStdOut(.{ .basename = r[2] }), b.fmt("config/{s}", .{r[2]}));
    }
    _ = gen.add("config/aom_version.h",
        \\#define VERSION_MAJOR 3
        \\#define VERSION_MINOR 15
        \\#define VERSION_PATCH 3
        \\#define VERSION_EXTRA ""
        \\#define VERSION_PACKED ((VERSION_MAJOR << 16) | (VERSION_MINOR << 8) | (VERSION_PATCH))
        \\#define VERSION_STRING_NOSP "v3.15.3"
        \\#define VERSION_STRING " v3.15.3"
        \\
    );
    const cfg_c = gen.add("config/aom_config.c",
        \\#include "aom/aom_codec.h"
        \\const char *aom_codec_build_config(void) { return "wasm32 generic"; }
        \\
    );

    const lib = b.addLibrary(.{
        .name = "avif",
        .linkage = .static,
        .root_module = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true }),
    });
    const m = lib.root_module;
    m.addIncludePath(b.path("app/lib/avif/include"));
    m.addIncludePath(gen.getDirectory());
    m.addIncludePath(aom);
    m.addIncludePath(avif.path(b, "include"));
    m.addIncludePath(avif.path(b, "third_party/libyuv/include"));
    m.addCMacro("AVIF_CODEC_AOM", "1");
    m.addCMacro("AVIF_CODEC_AOM_ENCODE", "1");
    m.addCSourceFile(.{ .file = cfg_c, .flags = flags });
    m.addCSourceFile(.{ .file = b.path("app/lib/avif/encode.c"), .flags = flags });
    for (aom_sources) |s| m.addCSourceFiles(.{ .root = aom.path(b, s.dir), .files = s.files, .flags = flags });
    m.addCSourceFiles(.{ .root = avif.path(b, "src"), .files = &.{
        "alpha.c",   "avif.c",    "codec_aom.c", "colr.c",                 "colrconvert.c",     "diag.c",
        "exif.c",    "gainmap.c", "io.c",        "mem.c",                  "obu.c",             "properties.c",
        "rawdata.c", "read.c",    "reformat.c",  "reformat_libsharpyuv.c", "reformat_libyuv.c", "sampletransform.c",
        "scale.c",   "stream.c",  "utils.c",     "write.c",
    }, .flags = flags });
    // The bundled libyuv subset `avifImageScale` needs.
    m.addCSourceFiles(.{ .root = avif.path(b, "third_party/libyuv/source"), .files = &.{
        "scale.c", "scale_common.c", "scale_any.c", "row_common.c", "planar_functions.c",
    }, .flags = flags });

    const mod = b.createModule(.{
        .root_source_file = b.path("app/lib/avif/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    mod.linkLibrary(lib);
    return mod;
}

const config = [_]struct { []const u8, u8 }{
    .{ "AOM_ARCH_AARCH64", 0 },                    .{ "AOM_ARCH_ARM", 0 },                      .{ "AOM_ARCH_PPC", 0 },
    .{ "AOM_ARCH_RISCV", 0 },                      .{ "AOM_ARCH_X86", 0 },                      .{ "AOM_ARCH_X86_64", 0 },
    .{ "HAVE_ARM_CRC32", 0 },                      .{ "HAVE_AVX512", 0 },                       .{ "HAVE_PTHREAD_SETNAME_NP", 0 },
    .{ "CONFIG_HIGHWAY", 0 },                      .{ "HAVE_AVX", 0 },                          .{ "HAVE_AVX2", 0 },
    .{ "HAVE_FEXCEPT", 0 },                        .{ "HAVE_MMX", 0 },                          .{ "HAVE_NEON", 0 },
    .{ "HAVE_NEON_DOTPROD", 0 },                   .{ "HAVE_NEON_I8MM", 0 },                    .{ "HAVE_PTHREAD_H", 0 },
    .{ "HAVE_RVV", 0 },                            .{ "HAVE_SSE", 0 },                          .{ "HAVE_SSE2", 0 },
    .{ "HAVE_SSE3", 0 },                           .{ "HAVE_SSE4_1", 0 },                       .{ "HAVE_SSE4_2", 0 },
    .{ "HAVE_SSSE3", 0 },                          .{ "HAVE_SVE", 0 },                          .{ "HAVE_SVE2", 0 },
    .{ "HAVE_UNISTD_H", 0 },                       .{ "HAVE_VSX", 0 },                          .{ "HAVE_WXWIDGETS", 0 },
    .{ "CONFIG_ACCOUNTING", 0 },                   .{ "CONFIG_ANALYZER", 0 },                   .{ "CONFIG_AV1_DECODER", 0 },
    .{ "CONFIG_AV1_ENCODER", 1 },                  .{ "CONFIG_AV1_HIGHBITDEPTH", 0 },           .{ "CONFIG_AV1_TEMPORAL_DENOISING", 0 },
    .{ "CONFIG_BIG_ENDIAN", 0 },                   .{ "CONFIG_BITRATE_ACCURACY", 0 },           .{ "CONFIG_BITRATE_ACCURACY_BL", 0 },
    .{ "CONFIG_BITSTREAM_DEBUG", 0 },              .{ "CONFIG_COEFFICIENT_RANGE_CHECKING", 0 }, .{ "CONFIG_COLLECT_COMPONENT_TIMING", 0 },
    .{ "CONFIG_COLLECT_PARTITION_STATS", 0 },      .{ "CONFIG_COLLECT_RD_STATS", 0 },           .{ "CONFIG_CWG_C013", 0 },
    .{ "CONFIG_CWG_E050", 0 },                     .{ "CONFIG_DEBUG", 0 },                      .{ "CONFIG_DENOISE", 0 },
    .{ "CONFIG_DISABLE_FULL_PIXEL_SPLIT_8X8", 1 }, .{ "CONFIG_ENTROPY_STATS", 0 },              .{ "CONFIG_EXCLUDE_SIMD_MISMATCH", 0 },
    .{ "CONFIG_FPMT_TEST", 0 },                    .{ "CONFIG_GCC", 0 },                        .{ "CONFIG_GCOV", 0 },
    .{ "CONFIG_GPROF", 0 },                        .{ "CONFIG_INSPECTION", 0 },                 .{ "CONFIG_INTERNAL_STATS", 0 },
    .{ "CONFIG_INTER_STATS_ONLY", 0 },             .{ "CONFIG_LIBVMAF_PSNR_PEAK", 1 },          .{ "CONFIG_LIBYUV", 0 },
    .{ "CONFIG_MAX_DECODE_PROFILE", 0 },           .{ "CONFIG_MISMATCH_DEBUG", 0 },             .{ "CONFIG_MULTITHREAD", 0 },
    .{ "CONFIG_NN_V2", 0 },                        .{ "CONFIG_NORMAL_TILE_MODE", 0 },           .{ "CONFIG_OPTICAL_FLOW_API", 0 },
    .{ "CONFIG_OS_SUPPORT", 0 },                   .{ "CONFIG_OUTPUT_FRAME_SIZE", 0 },          .{ "CONFIG_PARTITION_SEARCH_ORDER", 0 },
    .{ "CONFIG_PIC", 0 },                          .{ "CONFIG_QUANT_MATRIX", 1 },               .{ "CONFIG_RATECTRL_LOG", 0 },
    .{ "CONFIG_RD_COMMAND", 0 },                   .{ "CONFIG_RD_DEBUG", 0 },                   .{ "CONFIG_REALTIME_ONLY", 0 },
    .{ "CONFIG_RT_ML_PARTITIONING", 0 },           .{ "CONFIG_RUNTIME_CPU_DETECT", 0 },         .{ "CONFIG_SALIENCY_MAP", 0 },
    .{ "CONFIG_SHARED", 0 },                       .{ "CONFIG_SIZE_LIMIT", 0 },                 .{ "CONFIG_SPEED_STATS", 0 },
    .{ "CONFIG_TFLITE", 0 },                       .{ "CONFIG_THREE_PASS", 0 },                 .{ "CONFIG_TUNE_BUTTERAUGLI", 0 },
    .{ "CONFIG_TUNE_VMAF", 0 },                    .{ "CONFIG_WEBM_IO", 0 },                    .{ "DECODE_HEIGHT_LIMIT", 0 },
    .{ "DECODE_WIDTH_LIMIT", 0 },                  .{ "FORCE_HIGHBITDEPTH_DECODING", 0 },       .{ "STATIC_LINK_JXL", 0 },
};

const Src = struct { dir: []const u8, files: []const []const u8 };

const aom_sources = [_]Src{
    .{ .dir = "aom/src", .files = &.{ "aom_codec.c", "aom_encoder.c", "aom_image.c", "aom_integer.c" } },
    .{ .dir = "aom_mem", .files = &.{"aom_mem.c"} },
    .{ .dir = "aom_scale", .files = &.{ "aom_scale_rtcd.c", "generic/yv12config.c", "generic/yv12extend.c" } },
    .{ .dir = "aom_util", .files = &.{"aom_thread.c"} },
    .{ .dir = "aom_dsp", .files = &.{
        "aom_dsp_rtcd.c",   "aom_convolve.c",    "bitreader_buffer.c", "bitwriter_buffer.c", "blend_a64_hmask.c",
        "blend_a64_mask.c", "blend_a64_vmask.c", "entcode.c",          "intrapred.c",        "loopfilter.c",
        "odintrin.c",       "avg.c",             "bitwriter.c",        "entenc.c",           "fft.c",
        "fwd_txfm.c",       "psnr.c",            "quantize.c",         "sad.c",              "sad_av1.c",
        "subtract.c",       "ssim.c",            "sum_squares.c",      "variance.c",         "sse.c",
        "blk_sse_sum.c",
    } },
    .{ .dir = "aom_dsp", .files = &.{
        "pyramid.c",                 "binary_codes_writer.c",             "flow_estimation/corner_detect.c", "flow_estimation/corner_match.c",
        "flow_estimation/disflow.c", "flow_estimation/flow_estimation.c", "grain_table.c",                   "noise_model.c",
        "noise_util.c",              "flow_estimation/ransac.c",
    } },
    .{ .dir = "common", .files = &.{"args_helper.c"} },
    .{ .dir = "av1", .files = &.{ "arg_defs.c", "av1_cx_iface.c" } },
    .{ .dir = "av1/common", .files = &.{
        "av1_rtcd.c",   "alloccommon.c", "av1_inv_txfm1d.c", "av1_inv_txfm2d.c", "av1_loopfilter.c", "av1_txfm.c",
        "blockd.c",     "cdef.c",        "cdef_block.c",     "common_data.c",    "convolve.c",       "debugmodes.c",
        "entropy.c",    "entropymode.c", "entropymv.c",      "frame_buffers.c",  "idct.c",           "mvref_common.c",
        "obu_util.c",   "pred_common.c", "quant_common.c",   "reconinter.c",     "reconintra.c",     "resize.c",
        "scale.c",      "scan.c",        "seg_common.c",     "thread_common.c",  "tile_common.c",    "timing.c",
        "txb_common.c",
    } },
    .{ .dir = "av1/common", .files = &.{ "cfl.c", "restoration.c", "warped_motion.c" } },
    .{ .dir = "av1/encoder", .files = &.{
        "aq_complexity.c",      "aq_cyclicrefresh.c",     "aq_variance.c",   "allintra_vis.c",      "av1_ext_ratectrl.c",   "av1_fwd_txfm1d.c",
        "av1_fwd_txfm2d.c",     "av1_quantize.c",         "bitstream.c",     "compound_type.c",     "context_tree.c",       "cost.c",
        "encodeframe.c",        "encodeframe_utils.c",    "encodemb.c",      "encodemv.c",          "encode_strategy.c",    "encoder.c",
        "encoder_utils.c",      "encodetxb.c",            "ethread.c",       "extend.c",            "external_partition.c", "hash.c",
        "hash_motion.c",        "hybrid_fwd_txfm.c",      "interp_search.c", "level.c",             "lookahead.c",          "mcomp.c",
        "ml.c",                 "motion_search_facade.c", "mv_prec.c",       "palette.c",           "partition_search.c",   "partition_strategy.c",
        "pickcdef.c",           "picklpf.c",              "ratectrl.c",      "rd.c",                "rdopt.c",              "nonrd_pickmode.c",
        "nonrd_opt.c",          "reconinter_enc.c",       "segmentation.c",  "speed_features.c",    "superres_scale.c",     "svc_layercontext.c",
        "tokenize.c",           "tx_search.c",            "txb_rdopt.c",     "intra_mode_search.c", "wedge_utils.c",        "var_based_part.c",
        "av1_noise_estimate.c", "dwt.c",
    } },
    .{ .dir = "av1/encoder", .files = &.{
        "cnn.c",     "firstpass.c",       "global_motion.c", "global_motion_facade.c", "gop_structure.c", "pass2_strategy.c",
        "pickrst.c", "temporal_filter.c", "tpl_model.c",
    } },
    .{ .dir = "third_party", .files = &.{ "fastfeat/fast.c", "fastfeat/fast_9.c", "fastfeat/nonmax.c", "vector/vector.c" } },
};
