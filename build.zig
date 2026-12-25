const std = @import("std");
const kit = @import("kit");
const ziex = @import("ziex");
const libical = @import("app/lib/ical/build_ical.zig");
const highlight = @import("app/lib/highlight/build_highlight.zig");
const webp = @import("app/lib/webp/build_webp.zig");
const avif = @import("app/lib/avif/build_avif.zig");

pub fn build(b: *std.Build) !void {
    // --- Target and Optimize from `zig build` arguments ---
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // --- Ziex App Executable ---
    const app_exe = b.addExecutable(.{
        .name = "nurulhudaapon_com",
        .root_module = b.createModule(.{
            .root_source_file = b.path("app/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const ui = kit.init(b, .{ .prefix = "kit-", .icons = .lucide });

    // --- Ziex setup: wires dependencies and adds `zx`/`dev` build steps ---
    var ziex_b = try ziex.init(b, app_exe, .{
        .cli = .{ .optimize = optimize },
        .app = .{
            .styles = &.{ui.styles()},
            .features = .{
                .kv = .enabled,
                .sqlite = .enabled,
                .cache = .enabled,
                .bucket = .enabled,
            },
            .server = .{
                .transport = if (target.result.cpu.arch.isWasm()) .auto else .std,
            },
            .client = .{
                .bindings = .{
                    .build = .enabled,
                    .install_subdir = "bindings",
                },
            },
        },
    });

    ui.addImport(ziex_b);

    // Pure Zig: the same module serves the server, client and worker.
    ziex_b.addImport("markz", b.dependency("markz", .{ .target = target, .optimize = optimize }).module("markz"));
    const xml_mod = b.dependency("xml", .{ .target = target, .optimize = optimize }).module("xml");
    ziex_b.addImport("xml", xml_mod);

    for (ziex_b.platforms) |p| {
        if (p.kind == .server) {
            const lunasvg_mod = b.dependency("lunasvg", .{ .target = p.libcTarget(), .optimize = p.optimize }).module("lunasvg");
            p.linkLibc(lunasvg_mod);
            p.addImport("lunasvg", lunasvg_mod);
            p.addImport("geist_fonts", addGeistFontsModule(b));
            const ical_mod = libical.addLibical(b, p.libcTarget(), p.optimize);
            p.linkLibc(ical_mod);
            p.addImport("ical", ical_mod);
        }
        // The post editor's image worker (`pages/admin/posts/[slug]/image/worker.zig`) encodes WebP and AVIF.
        if (p.kind == .worker) {
            inline for (.{ .{ "webp", webp.addWebp(b, p.libcTarget(), p.optimize) }, .{ "avif", avif.addAvif(b, p.libcTarget(), p.optimize) } }) |lib| {
                p.linkLibc(lib[1]);
                p.addImport(lib[0], lib[1]);
            }
        }
        if (p.kind != .client) {
            const highlight_mod = highlight.addHighlight(b, p.libcTarget(), p.optimize);
            p.linkLibc(highlight_mod);
            p.addImport("highlight", highlight_mod);
        }
    }

    // --- Unit tests ---
    const test_step = b.step("test", "Run unit tests");
    const tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("app/tests.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "ical", .module = libical.addLibical(b, target, optimize) },
            .{ .name = "xml", .module = xml_mod },
        },
    }) });
    test_step.dependOn(&b.addRunArtifact(tests).step);
}

fn addGeistFontsModule(b: *std.Build) *std.Build.Module {
    const geist = b.dependency("geist_font", .{});
    const wf = b.addWriteFiles();
    _ = wf.addCopyFile(geist.path("Geist/ttf/Geist-Regular.ttf"), "Geist-Regular.ttf");
    _ = wf.addCopyFile(geist.path("Geist/ttf/Geist-Bold.ttf"), "Geist-Bold.ttf");
    const root = wf.add("root.zig",
        \\pub const regular = @embedFile("Geist-Regular.ttf");
        \\pub const bold = @embedFile("Geist-Bold.ttf");
        \\
    );
    return b.createModule(.{
        .root_source_file = root,
    });
}
