const zx = @import("zx");

const max_639 = "@media (max-width: 639px)";
const min_860 = "@media (min-width: 860px)";
const light = "@media (prefers-color-scheme: light)";
const reduced_motion = "@media (prefers-reduced-motion: reduce)";

pub const page: zx.Style = .{
    .vars = &.{
        .{ "bg", .hex(0x09090b) },
        .{ "surface", .raw("rgba(255, 255, 255, 0.03)") },
        .{ "surface-hover", .raw("rgba(255, 255, 255, 0.055)") },
        .{ "border", .raw("rgba(255, 255, 255, 0.08)") },
        .{ "border-strong", .raw("rgba(255, 255, 255, 0.16)") },
        .{ "text", .hex(0xd4d4d8) },
        .{ "heading", .hex(0xfafafa) },
        .{ "muted", .hex(0xa1a1aa) },
        .{ "faint", .hex(0x71717a) },
        .{ "accent", .hex(0xf7a41d) },
        .{ "accent-soft", .raw("rgba(247, 164, 29, 0.12)") },
        .{ "shadow", .raw("0 1px 2px rgba(0, 0, 0, 0.4), 0 8px 24px rgba(0, 0, 0, 0.25)") },
        .{ "nav-bg", .raw("rgba(9, 9, 11, 0.72)") },
        .{ "code-bg", .hex(0x0f0f12) },
        .{ "lang-zig", .hex(0xf7a41d) },
        .{ "lang-ts", .hex(0x3178c6) },
        .{ "lang-shell", .hex(0x89e051) },
        .{ "radius", .px(16) },
        .{ "max", .rem(64) },
        .{ "gutter", .rem(1) },
        .{ "mono", .raw("ui-monospace, \"SF Mono\", SFMono-Regular, Menlo, Monaco, Consolas, \"Liberation Mono\", monospace") },
    },
    .nest = &.{
        .{ light, .{
            .vars = &.{
                .{ "bg", .hex(0xfafafa) },
                .{ "surface", .hex(0xffffff) },
                .{ "surface-hover", .hex(0xffffff) },
                .{ "border", .hex(0xe4e4e7) },
                .{ "border-strong", .hex(0xd4d4d8) },
                .{ "text", .hex(0x3f3f46) },
                .{ "heading", .hex(0x09090b) },
                .{ "muted", .hex(0x52525b) },
                .{ "faint", .hex(0x71717a) },
                .{ "accent", .hex(0xb45309) },
                .{ "accent-soft", .raw("rgba(180, 83, 9, 0.08)") },
                .{ "shadow", .raw("0 1px 2px rgba(0, 0, 0, 0.04), 0 8px 24px rgba(0, 0, 0, 0.06)") },
                .{ "nav-bg", .raw("rgba(250, 250, 250, 0.8)") },
                .{ "code-bg", .hex(0x18181b) },
            },
        } },
    },
    .sm = &.{
        .vars = &.{
            .{ "gutter", .rem(1.5) },
        },
    },
};

pub const rules: []const zx.style.Nested = &.{
    .{ ":where(.dev-page, .dev-page *), :where(.dev-page, .dev-page *)::before, :where(.dev-page, .dev-page *)::after", .{ .box_sizing = .border_box } },
    .{ "html:where(.dev-page)", .{ .scroll_behavior = .smooth, .scroll_padding_top = .rem(5) } },
    .{ ":where(.dev-page) body", .{
        .margin = .px(0),
        .font_family = .raw("\"Inter\", ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, \"Segoe UI\", Roboto, sans-serif"),
        .font_size = .rem(1),
        .line_height = .number(1.6),
        .color = .variable("text"),
        .background = .variable("bg"),
        .overflow_x = .clip,
        .extra = "-webkit-font-smoothing: antialiased; ",
    } },
    .{ ":where(.dev-page) a", .{ .color = .inherit } },
    .{ ":where(.dev-page, .dev-page *)::selection", .{ .background = .variable("accent"), .color = .variable("bg") } },
    .{ ":where(.dev-page, .dev-page *):focus-visible", .{
        .outline = .raw("2px solid var(--accent)"),
        .outline_offset = .px(3),
        .border_radius = .px(6),
    } },
    .{ reduced_motion, .{ .nest = &.{.{ "html:where(.dev-page)", .{ .scroll_behavior = .auto } }} } },
};

pub const sr_only: zx.Style = .{
    .position = .absolute,
    .width = .px(1),
    .height = .px(1),
    .margin = .px(-1),
    .padding = .px(0),
    .overflow = .hidden,
    .clip = .raw("rect(0 0 0 0)"),
    .white_space = .nowrap,
    .border = .px(0),
};

pub const icon: zx.Style = .{
    .width = .em(1),
    .height = .em(1),
    .flex_shrink = .number(0),
};

pub const main: zx.Style = .{
    .nest = &.{
        .{ "& > section", .{
            .width = .percent(100),
            .max_width = .variable("max"),
            .margin_inline = .auto,
            .padding_inline = .variable("gutter"),
        } },
        .{ "& > .dev-cta", .{
            .max_width = .raw("calc(var(--max) - 2 * var(--gutter))"),
            .margin_bottom = .rem(1),
            .padding = .rem(2),
            .border_radius = .px(20),
            .border = .raw("1px solid var(--border)"),
            .background = .variable("surface"),
        } },
        .{ max_639, .{
            .nest = &.{
                .{ "& > .dev-cta", .{ .margin_inline = .variable("gutter"), .width = .auto, .padding = .rem(1.5) } },
            },
        } },
    },
};

pub const footer: zx.Style = .{
    .width = .percent(100),
    .max_width = .variable("max"),
    .margin_inline = .auto,
    .padding_inline = .variable("gutter"),
    .display = .flex,
    .flex_wrap = .wrap,
    .align_items = .center,
    .justify_content = .space_between,
    .gap = .rem(0.75),
    .padding_block = .rem2(2, 2.5),
    .font_size = .rem(0.825),
    .color = .variable("faint"),
    .nest = &.{
        .{ "& a", .{ .color = .variable("muted"), .text_decoration = .none } },
        .{ "& a:hover", .{ .color = .variable("accent") } },
    },
};

pub const nav: zx.Style = .{
    .position = .sticky,
    .top = .px(0),
    .z_index = .number(50),
    .background = .variable("nav-bg"),
    .backdrop_filter = .raw("saturate(1.4) blur(12px)"),
    .border_bottom = .raw("1px solid var(--border)"),
    .extra = "-webkit-backdrop-filter: saturate(1.4) blur(12px); ",
};

pub const nav_inner: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .justify_content = .space_between,
    .gap = .rem(1),
    .max_width = .variable("max"),
    .height = .rem(3.5),
    .margin_inline = .auto,
    .padding_inline = .variable("gutter"),
};

pub const nav_brand: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.55),
    .font_weight = .number(800),
    .font_size = .rem(1.05),
    .letter_spacing = .em(-0.04),
    .color = .variable("heading"),
    .text_decoration = .none,
};

pub const nav_brand_dot: zx.Style = .{
    .color = .variable("accent"),
};

pub const nav_links: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.25),
};

pub const nav_link: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.25),
    .padding = .rem2(0.4, 0.7),
    .border_radius = .px(999),
    .font_size = .rem(0.875),
    .font_weight = .number(500),
    .color = .variable("muted"),
    .text_decoration = .none,
    .transition = .raw("color 0.15s ease, background 0.15s ease"),
    .hover = &.{ .color = .variable("heading"), .background = .variable("surface-hover") },
    .nest = &.{
        .{ "& .dev-icon", .{ .width = .em(0.85), .height = .em(0.85), .opacity = .number(0.7) } },
    },
};

pub const nav_link_icon: zx.Style = .{
    .nest = &.{
        .{ "& .dev-icon", .{ .width = .rem(1.1), .height = .rem(1.1), .opacity = .number(1) } },
    },
};

pub const eyebrow: zx.Style = .{
    .margin = .raw("0 0 0.5rem"),
    .font_size = .rem(0.875),
    .font_weight = .number(500),
    .color = .variable("faint"),
};

pub const section_title: zx.Style = .{
    .margin = .px(0),
    .font_size = .raw("clamp(1.5rem, 4vw, 2rem)"),
    .font_weight = .number(750),
    .line_height = .number(1.15),
    .letter_spacing = .em(-0.03),
    .color = .variable("heading"),
};

pub const section_title_sm: zx.Style = .{
    .font_size = .rem(1.125),
    .letter_spacing = .em(-0.02),
};

pub const btn: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.5),
    .padding = .rem2(0.65, 1.15),
    .border_radius = .px(999),
    .border = .raw("1px solid transparent"),
    .font_size = .rem(0.9),
    .font_weight = .number(600),
    .text_decoration = .none,
    .transition = .raw("transform 0.15s ease, border-color 0.15s ease, background 0.15s ease"),
    .hover = &.{ .transform = .raw("translateY(-1px)") },
    .nest = &.{
        .{ "& .dev-icon", .{ .width = .rem(1), .height = .rem(1) } },
    },
};

pub const btn_primary: zx.Style = .{
    .background = .variable("heading"),
    .color = .variable("bg"),
};

pub const btn_ghost: zx.Style = .{
    .background = .variable("surface"),
    .border_color = .variable("border"),
    .color = .variable("heading"),
    .hover = &.{ .border_color = .variable("border-strong") },
};

pub const hero: zx.Style = .{
    .padding_block = .rem2(4, 3),
    .sm = &.{ .padding_block = .rem2(6, 4) },
};

pub const hero_title: zx.Style = .{
    .max_width = .rem(44),
    .margin = .raw("0 0 1.25rem"),
    .font_size = .raw("clamp(2rem, 6vw, 3.25rem)"),
    .font_weight = .number(700),
    .line_height = .number(1.08),
    .letter_spacing = .em(-0.035),
    .color = .variable("heading"),
    .text_wrap = .balance,
};

pub const hero_sub: zx.Style = .{
    .max_width = .rem(36),
    .margin = .raw("0 0 2rem"),
    .font_size = .rem(1.075),
    .line_height = .number(1.65),
    .color = .variable("muted"),
};

pub const hero_actions: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .gap = .rem(0.75),
};

pub const metrics: zx.Style = .{
    .display = .flex,
    .gap = .rem(2.5),
    .margin = .raw("3rem 0 0"),
    .padding_top = .rem(1.25),
    .border_top = .raw("1px solid var(--border)"),
};

pub const metric: zx.Style = .{
    .display = .flex,
    .flex_direction = .column_reverse,
    .nest = &.{
        .{ "& dt", .{ .font_size = .rem(0.75), .color = .variable("faint") } },
        .{ "& dd", .{ .margin = .raw("0.15rem 0 0") } },
    },
};

pub const metric_num: zx.Style = .{
    .font_size = .rem(1.5),
    .font_weight = .number(650),
    .letter_spacing = .em(-0.03),
    .color = .variable("heading"),
    .font_variant_numeric = .tabular_nums,
};

pub const spotlight: zx.Style = .{
    .display = .grid,
    .gap = .rem(1.5),
    .margin_bottom = .rem(5),
    .nest = &.{
        .{ min_860, .{
            .grid_template_columns = .raw("1fr 1.05fr"),
            .align_items = .center,
            .gap = .rem(2.5),
        } },
        .{ "& .dev-stats", .{ .font_size = .rem(0.9) } },
    },
};

pub const spotlight_copy: zx.Style = .{
    .position = .relative,
};

pub const spotlight_title: zx.Style = .{
    .margin = .raw("0 0 0.75rem"),
    .font_size = .raw("clamp(1.75rem, 4.5vw, 2.25rem)"),
    .font_weight = .number(700),
    .letter_spacing = .em(-0.03),
    .line_height = .number(1),
    .color = .variable("heading"),
    .nest = &.{
        .{ "& a", .{ .text_decoration = .none } },
        .{ "& a:hover", .{ .color = .variable("accent") } },
    },
};

pub const spotlight_desc: zx.Style = .{
    .margin = .raw("0 0 1.25rem"),
    .color = .variable("muted"),
};

pub const spotlight_points: zx.Style = .{
    .display = .grid,
    .gap = .rem(0.5),
    .margin = .raw("0 0 1.5rem"),
    .padding = .px(0),
    .list_style = .none,
    .font_size = .rem(0.925),
    .nest = &.{
        .{ "& li", .{ .padding_left = .rem(1), .position = .relative } },
        .{ "& li::before", .{
            .content = .raw("\"–\""),
            .position = .absolute,
            .left = .px(0),
            .color = .variable("faint"),
        } },
    },
};

pub const spotlight_foot: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .align_items = .center,
    .gap = .rem(1),
};

pub const chip_link: zx.Style = .{
    .position = .relative,
    .z_index = .number(1),
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.3),
    .padding = .rem2(0.3, 0.7),
    .border_radius = .px(999),
    .border = .raw("1px solid var(--border)"),
    .font_size = .rem(0.825),
    .font_weight = .number(600),
    .color = .variable("heading"),
    .text_decoration = .none,
    .hover = &.{ .border_color = .variable("accent"), .color = .variable("accent") },
};

pub const code: zx.Style = .{
    .margin = .px(0),
    .min_width = .px(0),
    .border_radius = .variable("radius"),
    .border = .raw("1px solid var(--border)"),
    .background = .variable("code-bg"),
    .box_shadow = .variable("shadow"),
    .overflow = .hidden,
    .nest = &.{
        .{ "& pre", .{
            .margin = .px(0),
            .padding = .raw("1.1rem 1.25rem 1.3rem"),
            .overflow_x = .auto,
            .font_family = .variable("mono"),
            .font_size = .rem(0.8),
            .line_height = .number(1.7),
            .color = .hex(0xe4e4e7),
        } },
    },
};

pub const code_bar: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .padding = .rem2(0.6, 1),
    .border_bottom = .raw("1px solid rgba(255, 255, 255, 0.06)"),
};

pub const code_file: zx.Style = .{
    .font_family = .variable("mono"),
    .font_size = .rem(0.75),
    .color = .hex(0xa1a1aa),
};

pub const oss: zx.Style = .{
    .margin_bottom = .rem(4),
    .nest = &.{
        .{ "&:has(#lang-zig:checked) .dev-card:not([data-lang=\"Zig\"]), &:has(#lang-ts:checked) .dev-card:not([data-lang=\"TypeScript\"]), &:has(#lang-shell:checked) .dev-card:not([data-lang=\"Shell\"])", .{ .display = .none } },
    },
};

pub const oss_head: zx.Style = .{
    .display = .flex,
    .align_items = .flex_end,
    .justify_content = .space_between,
    .gap = .rem(1),
    .margin_bottom = .rem(1.25),
};

pub const see_all: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.25),
    .flex_shrink = .number(0),
    .font_size = .rem(0.85),
    .font_weight = .number(500),
    .color = .variable("muted"),
    .text_decoration = .none,
    .hover = &.{ .color = .variable("accent") },
};

pub const filters: zx.Style = .{
    .display = .flex,
    .gap = .rem(0.4),
    .margin = .raw("0 0 1.25rem"),
    .padding = .raw("0 0 0.25rem"),
    .border = .px(0),
    .overflow_x = .auto,
    .scrollbar_width = .none,
};

pub const filter: zx.Style = .{
    .nest = &.{
        .{ "& input", .{ .position = .absolute, .opacity = .number(0), .pointer_events = .none } },
        .{ "& label", .{
            .display = .inline_flex,
            .align_items = .center,
            .gap = .rem(0.45),
            .padding = .rem2(0.35, 0.8),
            .border_radius = .px(999),
            .border = .raw("1px solid var(--border)"),
            .background = .variable("surface"),
            .font_size = .rem(0.85),
            .font_weight = .number(500),
            .color = .variable("muted"),
            .white_space = .nowrap,
            .cursor = .pointer,
            .user_select = .none,
            .transition = .raw("color 0.15s ease, border-color 0.15s ease, background 0.15s ease"),
        } },
        .{ "& label:hover", .{ .color = .variable("heading"), .border_color = .variable("border-strong") } },
        .{ "& input:checked + label", .{
            .background = .variable("heading"),
            .border_color = .variable("heading"),
            .color = .variable("bg"),
        } },
        .{ "& input:focus-visible + label", .{ .outline = .raw("2px solid var(--accent)"), .outline_offset = .px(2) } },
    },
};

pub const filter_count: zx.Style = .{
    .font_size = .rem(0.75),
    .font_variant_numeric = .tabular_nums,
    .opacity = .number(0.6),
};

pub const card: zx.Style = .{
    .position = .relative,
    .display = .flex,
    .flex_direction = .column,
    .padding = .rem2(1, 1.1),
    .border_radius = .px(12),
    .border = .raw("1px solid var(--border)"),
    .background = .variable("surface"),
    .transition = .raw("border-color 0.15s ease, background 0.15s ease"),
    .hover = &.{ .border_color = .variable("border-strong"), .background = .variable("surface-hover") },
};

pub const grid: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(auto-fill, minmax(18rem, 1fr))"),
    .gap = .rem(0.75),
    .margin = .px(0),
    .padding = .px(0),
    .list_style = .none,
};

pub const card_title: zx.Style = .{
    .margin = .raw("0 0 0.35rem"),
    .font_size = .rem(1),
    .font_weight = .number(650),
    .letter_spacing = .em(-0.02),
    .color = .variable("heading"),
    .nest = &.{
        .{ "& a", .{ .text_decoration = .none } },
    },
};

pub const stretched: zx.Style = .{
    .after = &.{
        .content = .raw("\"\""),
        .position = .absolute,
        .inset = .px(0),
        .border_radius = .inherit,
    },
};

pub const card_desc: zx.Style = .{
    .flex = .number(1),
    .margin = .raw("0 0 0.875rem"),
    .font_size = .rem(0.875),
    .line_height = .number(1.5),
    .color = .variable("muted"),
};

pub const card_foot: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(1),
    .font_size = .rem(0.8),
};

pub const lang: zx.Style = .{
    .vars = &.{
        .{ "lang", .variable("faint") },
    },
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.4),
    .color = .variable("muted"),
    .before = &.{
        .content = .raw("\"\""),
        .width = .rem(0.6),
        .height = .rem(0.6),
        .border_radius = .px(999),
        .background = .variable("lang"),
    },
    .nest = &.{
        .{ "&[data-lang=\"Zig\"]", .{ .vars = &.{.{ "lang", .variable("lang-zig") }} } },
        .{ "&[data-lang=\"TypeScript\"]", .{ .vars = &.{.{ "lang", .variable("lang-ts") }} } },
        .{ "&[data-lang=\"Shell\"]", .{ .vars = &.{.{ "lang", .variable("lang-shell") }} } },
    },
};

pub const stats: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.85),
    .color = .variable("muted"),
    .font_variant_numeric = .tabular_nums,
};

pub const stat: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.3),
    .nest = &.{
        .{ "& .dev-icon", .{ .width = .rem(0.875), .height = .rem(0.875), .color = .variable("faint") } },
    },
};

pub const card_home: zx.Style = .{
    .position = .relative,
    .z_index = .number(1),
    .display = .grid,
    .place_items = .center,
    .width = .rem(1.75),
    .height = .rem(1.75),
    .margin_left = .auto,
    .border_radius = .px(999),
    .color = .variable("muted"),
    .transition = .raw("color 0.15s ease, background 0.15s ease"),
    .hover = &.{ .color = .variable("accent"), .background = .variable("accent-soft") },
};

pub const built: zx.Style = .{
    .margin_bottom = .rem(4),
};

pub const built_list: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(auto-fill, minmax(min(100%, 19rem), 1fr))"),
    .gap = .rem(0.5),
    .margin = .raw("1rem 0 0"),
    .padding = .px(0),
    .list_style = .none,
    .nest = &.{
        .{ "& a", .{
            .display = .flex,
            .align_items = .center,
            .gap = .rem(0.6),
            .padding = .rem2(0.75, 1),
            .border_radius = .px(12),
            .border = .raw("1px solid var(--border)"),
            .font_size = .rem(0.875),
            .text_decoration = .none,
            .transition = .raw("border-color 0.15s ease"),
        } },
        .{ "& a:hover", .{ .border_color = .variable("border-strong") } },
        .{ "& .dev-icon", .{ .color = .variable("faint") } },
    },
};

pub const built_name: zx.Style = .{
    .font_weight = .number(600),
    .color = .variable("heading"),
};

pub const built_note: zx.Style = .{
    .margin_left = .auto,
    .white_space = .nowrap,
    .font_size = .rem(0.75),
    .color = .variable("faint"),
};

pub const cta: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .align_items = .center,
    .justify_content = .space_between,
    .gap = .rem(1.5),
};

pub const cta_title: zx.Style = .{
    .margin = .raw("0 0 0.35rem"),
    .font_size = .rem(1.35),
    .font_weight = .number(750),
    .letter_spacing = .em(-0.02),
    .color = .variable("heading"),
};

pub const cta_sub: zx.Style = .{
    .max_width = .rem(30),
    .margin = .px(0),
    .font_size = .rem(0.925),
    .color = .variable("muted"),
};

pub const cta_actions: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .gap = .rem(0.75),
};

pub const footer_links: zx.Style = .{
    .display = .flex,
    .gap = .rem(1.25),
};
