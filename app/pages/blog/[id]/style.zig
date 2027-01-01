const zx = @import("zx");

// Post detail
pub const back: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.5),
    .padding = .rem2(0.5, 0),
    .margin_bottom = .rem(1),
    .font_size = .rem(0.875),
    .font_weight = .number(500),
    .color = .variable("color-text-secondary"),
    .transition = .raw("color 0.15s ease"),
    .hover = &.{ .color = .variable("color-text") },
    .nest = &.{
        .{ "& svg", .{ .width = .rem(1), .height = .rem(1) } },
    },
};

pub const title: zx.Style = .{
    .font_size = .rem(2.25),
    .font_weight = .number(700),
    .line_height = .number(1.2),
    .color = .variable("color-text"),
    .margin = .raw("0 0 1rem"),
};

pub const cover: zx.Style = .{
    .display = .block,
    .width = .percent(100),
    .aspect_ratio = .raw("16 / 9"),
    .object_fit = .cover,
    .border_radius = .rem(0.75),
    .margin_bottom = .rem(1),
};

pub const subtitle: zx.Style = .{
    .font_size = .rem(1.25),
    .color = .variable("color-text-secondary"),
    .margin = .raw("0 0 1rem"),
};

pub const meta: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(1),
    .font_size = .rem(0.875),
    .color = .variable("color-text-muted"),
    .margin_bottom = .rem(1.5),
};

pub const header: zx.Style = .{
    .margin_bottom = .rem(0.75),
};

// Post prose
pub const content: zx.Style = .{
    .max_width = .raw("65ch"),
    .color = .variable("foreground"),
    .line_height = .number(1.75),
    .overflow_x = .hidden,
    .nest = &.{
        .{ "& > * + *", .{ .margin_top = .em(1.25) } },
        .{ "& h1, & h2, & h3, & h4", .{
            .color = .variable("color-text"),
            .line_height = .number(1.3),
            .margin_top = .em(1.75),
            .margin_bottom = .em(0.75),
        } },
        .{ "& h1", .{ .font_size = .em(2.25), .font_weight = .number(700) } },
        .{ "& h2", .{ .font_size = .em(1.5), .font_weight = .number(700) } },
        .{ "& h3", .{ .font_size = .em(1.25), .font_weight = .number(600) } },
        .{ "& h4", .{ .font_size = .em(1.125), .font_weight = .number(600) } },
        .{ "& p", .{ .margin = .em2(1.25, 0) } },
        .{ "& a", .{
            .color = .variable("color-link"),
            .text_decoration = .underline,
            .font_weight = .number(500),
        } },
        .{ "& a:hover", .{ .color = .hex(0x2563eb) } },
        .{ "& strong", .{ .color = .variable("color-text"), .font_weight = .number(600) } },
        .{ "& ul, & ol", .{ .margin = .em2(1.25, 0), .padding_left = .em(1.625) } },
        .{ "& ul", .{ .list_style_type = .raw("disc") } },
        .{ "& ol", .{ .list_style_type = .raw("decimal") } },
        .{ "& li", .{ .margin = .em2(0.5, 0), .color = .variable("foreground") } },
        .{ "& blockquote", .{
            .font_weight = .number(500),
            .font_style = .italic,
            .border_left = .raw("0.25rem solid var(--color-border)"),
            .margin = .em2(1.6, 0),
            .padding_left = .em(1),
        } },
        .{ "& pre", .{
            .background = .hex(0x1f2937),
            .color = .hex(0xe5e7eb),
            .overflow_x = .auto,
            .font_size = .em(0.875),
            .line_height = .number(1.7),
            .margin = .em2(1.7, 0),
            .border_radius = .rem(0.375),
            .padding = .em2(0.85, 1.15),
            .font_family = .variable("font-mono"),
        } },
        .{ "& code", .{ .font_family = .variable("font-mono"), .font_size = .em(0.9) } },
        .{ "& :not(pre) > code", .{
            .background = .raw("color-mix(in srgb, var(--color-nav) 80%, transparent)"),
            .padding = .em2(0.15, 0.35),
            .border_radius = .rem(0.25),
        } },
        .{ "& img, & .image--center, & .mx-auto", .{
            .max_width = .percent(100),
            .height = .auto,
            .display = .block,
            .margin = .raw("2em auto"),
            .border_radius = .rem(0.375),
        } },
        .{ "& hr", .{
            .border = .none,
            .border_top = .raw("1.5px solid color-mix(in srgb, var(--color-text) 10%, transparent)"),
            .margin = .em2(3, 0),
        } },
        .{ "& .video-embed", .{
            .position = .relative,
            .width = .percent(100),
            .aspect_ratio = .raw("16 / 9"),
            .margin = .rem2(2, 0),
            .overflow = .hidden,
            .border_radius = .rem(0.5),
        } },
        .{ "& .video-embed iframe, & iframe.video-embed", .{
            .position = .absolute,
            .inset = .px(0),
            .width = .percent(100),
            .height = .percent(100),
            .border = .px(0),
        } },
        .{ "& iframe.video-embed", .{
            .position = .relative,
            .display = .block,
            .aspect_ratio = .raw("16 / 9"),
            .height = .auto,
        } },
        .{ "& ::highlight(kit-syntax-comment)", .{ .color = .hex(0x8b949e) } },
        .{ "& ::highlight(kit-syntax-keyword)", .{ .color = .hex(0xff7b72) } },
        .{ "& ::highlight(kit-syntax-string)", .{ .color = .hex(0xa5d6ff) } },
        .{ "& ::highlight(kit-syntax-number)", .{ .color = .hex(0x79c0ff) } },
        .{ "& ::highlight(kit-syntax-constant)", .{ .color = .hex(0x79c0ff) } },
        .{ "& ::highlight(kit-syntax-type)", .{ .color = .hex(0xffa657) } },
        .{ "& ::highlight(kit-syntax-function)", .{ .color = .hex(0xd2a8ff) } },
        .{ "& ::highlight(kit-syntax-property)", .{ .color = .hex(0x79c0ff) } },
        .{ "& ::highlight(kit-syntax-tag)", .{ .color = .hex(0x7ee787) } },
        .{ "& ::highlight(kit-syntax-attribute)", .{ .color = .hex(0xffa657) } },
        .{ "& ::highlight(kit-syntax-punctuation)", .{ .color = .hex(0xc9d1d9) } },
        .{ "& ::highlight(kit-syntax-inserted)", .{ .color = .hex(0x7ee787) } },
        .{ "& ::highlight(kit-syntax-deleted)", .{ .color = .hex(0xff7b72) } },
    },
};
