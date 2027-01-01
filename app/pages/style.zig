const zx = @import("zx");

const max_639 = "@media (max-width: 639px)";
const dark = "@media (prefers-color-scheme: dark)";

pub const site: zx.Style = .{
    .vars = &.{
        .{ "background", .hex(0xffffff) },
        .{ "foreground", .hex(0x171717) },
        .{ "color-text", .hex(0x000000) },
        .{ "color-text-secondary", .hex(0x525252) },
        .{ "color-text-muted", .hex(0x737373) },
        .{ "color-border", .hex(0xe5e5e5) },
        .{ "color-nav", .hex(0xf5f5f5) },
        .{ "color-nav-active", .hex(0xe5e5e5) },
        .{ "color-nav-hover", .hex(0xd4d4d4) },
        .{ "color-link", .hex(0x3b82f6) },
        .{ "color-link-accent", .hex(0x22c55e) },
        .{ "font-sans", .raw("ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, \"Segoe UI\", Roboto, \"Helvetica Neue\", Arial, sans-serif") },
        .{ "font-mono", .raw("ui-monospace, \"SF Mono\", SFMono-Regular, Menlo, Monaco, Consolas, \"Liberation Mono\", monospace") },
        .{ "max-width", .rem(56) },
        .{ "content-width", .rem(48) },
    },
    .nest = &.{
        .{ dark, .{
            .vars = &.{
                .{ "background", .hex(0x0a0a0a) },
                .{ "foreground", .hex(0xededed) },
                .{ "color-text", .hex(0xffffff) },
                .{ "color-text-secondary", .hex(0xd4d4d4) },
                .{ "color-text-muted", .hex(0xa3a3a3) },
                .{ "color-border", .hex(0x262626) },
                .{ "color-nav", .hex(0x171717) },
                .{ "color-nav-active", .hex(0x262626) },
                .{ "color-nav-hover", .hex(0x262626) },
            },
        } },
    },
};

pub const rules: []const zx.style.Nested = &.{
    .{ ":where(.site, .site *), :where(.site, .site *)::before, :where(.site, .site *)::after", .{ .box_sizing = .border_box, .margin = .px(0), .padding = .px(0) } },
    .{ "html:where(.site)", .{
        .color_scheme = .raw("light dark"),
        .overflow_y = .scroll,
        .scrollbar_gutter = .stable,
    } },
    .{ ":where(.site) body", .{
        .font_family = .variable("font-sans"),
        .font_size = .px(16),
        .line_height = .number(1.6),
        .color = .variable("color-text"),
        .background = .variable("background"),
        .min_height = .vh(100),
        .display = .grid,
        .grid_template_rows = .raw("1fr auto"),
        .grid_template_columns = .raw("minmax(0, 1fr)"),
        .extra = "-webkit-font-smoothing: antialiased; ",
    } },
    .{ ":where(.site) a", .{ .color = .inherit, .text_decoration = .none } },
    .{ ":where(.site) a:hover", .{ .text_decoration = .none } },
    .{ ":where(.site) a:focus-visible", .{ .outline = .raw("2px solid var(--color-text-muted)"), .outline_offset = .px(2) } },
    .{ ".hl .hl-comment", .{ .color = .hex(0x8b949e), .font_style = .italic } },
    .{ ".hl .hl-keyword, .hl .hl-conditional, .hl .hl-repeat, .hl .hl-exception, .hl .hl-include, .hl .hl-storageclass, .hl .hl-type-qualifier", .{ .color = .hex(0xff7b72) } },
    .{ ".hl .hl-string, .hl .hl-character", .{ .color = .hex(0xa5d6ff) } },
    .{ ".hl .hl-number, .hl .hl-float, .hl .hl-boolean, .hl .hl-literal, .hl .hl-constant, .hl .hl-string-escape, .hl .hl-escape", .{ .color = .hex(0x79c0ff) } },
    .{ ".hl .hl-function, .hl .hl-method", .{ .color = .hex(0xd2a8ff) } },
    .{ ".hl .hl-type, .hl .hl-constructor, .hl .hl-variable-builtin, .hl .hl-function-builtin, .hl .hl-builtin, .hl .hl-component, .hl .hl-constant-builtin, .hl .hl-attribute", .{ .color = .hex(0xffa657) } },
    .{ ".hl .hl-tag", .{ .color = .hex(0x7ee787) } },
    .{ ".hl .hl-property, .hl .hl-variable-member, .hl .hl-field, .hl .hl-tag-attribute", .{ .color = .hex(0x79c0ff) } },
    .{ ".hl .hl-operator, .hl .hl-punctuation", .{ .color = .hex(0xc9d1d9) } },
    // Scrollbar
    .{ ":where(.site, .site *)::-webkit-scrollbar", .{ .width = .px(8), .height = .px(8), .background = .transparent } },
    .{ ":where(.site, .site *)::-webkit-scrollbar-track", .{ .background = .transparent } },
    .{ ":where(.site, .site *)::-webkit-scrollbar-thumb", .{ .background = .raw("rgba(136, 136, 136, 0.5)"), .border_radius = .px(4) } },
    .{ ":where(.site, .site *)::-webkit-scrollbar-thumb:hover", .{ .background = .raw("rgba(102, 102, 102, 0.8)") } },
    .{ ":where(.site, .site *)", .{
        .scrollbar_width = .thin,
        .scrollbar_color = .raw("rgba(136, 136, 136, 0.5) transparent"),
    } },
    .{ "@keyframes tz-reveal", .{ .nest = &.{
        .{ "to", .{ .visibility = .visible } },
    } } },
};

pub const page_nav: zx.Style = .{
    .position = .sticky,
    .top = .px(0),
    .z_index = .number(50),
    .width = .percent(100),
    .padding = .rem2(0.75, 0),
    .margin_bottom = .rem(2),
    .background = .raw("color-mix(in srgb, var(--background) 80%, transparent)"),
    .backdrop_filter = .raw("blur(4px)"),
    .nest = &.{
        .{ max_639, .{ .width = .auto, .margin_inline = .rem(-1), .padding_inline = .rem(1) } },
    },
    .sm = &.{ .margin_bottom = .rem(2) },
};

pub const nav: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .gap = .rem(0.75),
    .font_size = .rem(1),
    .font_weight = .number(500),
    .sm = &.{ .gap = .rem(1.25), .font_size = .rem(1.125) },
};

pub const nav_link: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.25),
    .padding = .rem2(0.5, 1),
    .border_radius = .px(9999),
    .background = .variable("color-nav"),
    .color = .variable("color-text"),
    .box_shadow = .raw("0 1px 2px rgba(0, 0, 0, 0.05)"),
    .transition = .raw("background-color 0.15s ease"),
    .white_space = .nowrap,
    .hover = &.{ .background = .variable("color-nav-hover") },
    .nest = &.{
        .{ "&[aria-current]", .{ .background = .variable("color-nav-active"), .font_weight = .number(700) } },
        .{ "& svg", .{ .width = .rem(1), .height = .rem(1), .flex_shrink = .number(0) } },
    },
};

// Home
pub const page_home: zx.Style = .{
    .display = .flex,
    .flex_direction = .column_reverse,
    .align_items = .center,
    .justify_content = .center,
    .width = .percent(100),
    .max_width = .variable("max-width"),
    .margin = .raw("0 auto"),
    .padding = .rem(1),
    .gap = .rem(2),
    .sm = &.{ .flex_direction = .row, .gap = .rem(3), .padding = .rem(1) },
};

pub const home_copy: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .align_items = .center,
    .justify_content = .center,
    .gap = .rem(1),
    .text_align = .center,
    .sm = &.{
        .align_items = .flex_start,
        .text_align = .left,
        .gap = .rem(1.5),
        .order = .number(2),
    },
};

pub const home_portrait: zx.Style = .{
    .flex_shrink = .number(0),
    .margin_bottom = .rem(1),
    .sm = &.{ .margin_bottom = .px(0), .order = .number(1) },
};

pub const profile_image: zx.Style = .{
    .display = .block,
    .width = .px(280),
    .height = .px(280),
    .margin = .raw("0 auto"),
    .border_radius = .px(9999),
    .object_fit = .cover,
    .border = .raw("4px solid var(--color-border)"),
    .nest = &.{
        .{ dark, .{ .filter = .raw("grayscale(1)") } },
    },
};

pub const home_name: zx.Style = .{
    .font_size = .rem(2.25),
    .font_weight = .number(700),
    .line_height = .number(1.15),
    .color = .variable("color-text"),
    .margin = .px(0),
    .sm = &.{ .font_size = .rem(3.75) },
};

pub const home_role: zx.Style = .{
    .font_size = .rem(1.25),
    .font_weight = .number(500),
    .line_height = .number(1.4),
    .color = .variable("color-text-secondary"),
    .margin = .px(0),
    .nest = &.{
        .{ "& a", .{ .font_weight = .number(600), .color = .variable("color-text") } },
    },
    .sm = &.{ .font_size = .rem(1.5) },
};

pub const home_bio: zx.Style = .{
    .font_size = .rem(1.125),
    .line_height = .number(1.6),
    .color = .variable("color-text-muted"),
    .margin = .px(0),
    .nest = &.{
        .{ "& a", .{ .font_weight = .number(600), .color = .variable("color-text") } },
    },
    .sm = &.{ .font_size = .rem(1.25) },
};

// Inner pages (blog, about, post)
pub const page_inner: zx.Style = .{
    .width = .percent(100),
    .max_width = .variable("max-width"),
    .margin = .raw("0 auto"),
    .padding = .raw("1rem 1rem 3rem"),
    .sm = &.{ .padding = .raw("5rem 1rem 4rem") },
};

pub const page_inner_content: zx.Style = .{
    .width = .percent(100),
    .max_width = .variable("content-width"),
    .margin = .raw("0 auto"),
};

// About
pub const about_content: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(1.5),
    .font_size = .rem(1.125),
    .color = .variable("color-text-secondary"),
    .nest = &.{
        .{ "& p", .{ .margin = .px(0) } },
        .{ "& a", .{
            .color = .variable("color-link-accent"),
            .text_decoration = .underline,
            .white_space = .nowrap,
        } },
        .{ "& a:hover", .{ .opacity = .number(0.85) } },
    },
};

// Footer
pub const site_footer: zx.Style = .{
    .position = .sticky,
    .bottom = .px(0),
    .z_index = .number(55),
    .width = .percent(100),
    .display = .flex,
    .flex_direction = .row,
    .align_items = .center,
    .justify_content = .space_between,
    .gap = .rem(1),
    .padding = .rem2(0.75, 1),
    .border_top = .raw("1px solid var(--color-border)"),
    .background = .variable("background"),
    .font_size = .rem(0.875),
    .nest = &.{
        .{ "& .copyright", .{
            .color = .variable("color-text-secondary"),
            .font_size = .rem(0.75),
            .white_space = .nowrap,
            .overflow = .hidden,
            .text_overflow = .ellipsis,
        } },
    },
    .sm = &.{
        .position = .static,
        .padding = .rem2(1.2, 2),
        .nest = &.{
            .{ "& .copyright", .{ .font_size = .rem(0.875) } },
        },
    },
};

pub const copyright: zx.Style = .{};

pub const social_links: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.75),
    .nest = &.{
        .{ "& a", .{
            .color = .variable("color-text-secondary"),
            .display = .inline_flex,
            .transition = .raw("color 0.15s ease"),
        } },
        .{ "& a:hover", .{ .color = .variable("color-text") } },
        .{ "& svg", .{ .width = .rem(1), .height = .rem(1) } },
    },
    .sm = &.{
        .gap = .rem(1),
        .nest = &.{
            .{ "& svg", .{ .width = .rem(1.25), .height = .rem(1.25) } },
        },
    },
};

pub const form_hp: zx.Style = .{
    .position = .absolute,
    .left = .px(-10000),
    .width = .px(1),
    .height = .px(1),
    .opacity = .number(0),
};
