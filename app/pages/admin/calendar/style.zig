const zx = @import("zx");

const max_700 = "@media (max-width: 700px)";
const max_900 = "@media (max-width: 900px)";

pub const page: zx.Style = .{
    .flex = .number(1),
    .min_height = .px(0),
    .display = .flex,
    .flex_direction = .column,
};

pub const fit: zx.Style = .{
    .flex = .number(1),
    .min_height = .px(0),
    .display = .flex,
    .flex_direction = .column,
    .nest = &.{
        .{ "& > .admin-calendar-body", .{
            .flex = .number(1),
            .min_height = .px(0),
            .display = .flex,
            .flex_direction = .column,
        } },
    },
};

pub const body: zx.Style = .{
    .nest = &.{
        .{ "&[aria-busy=\"true\"] :is(.admin-calendar-stats, .admin-calendar-alloc, .admin-calendar-card)", .{ .opacity = .number(0.5) } },
    },
};

// While a week loads, dim what will change. The buttons stay live: taking pointer events away between pointerdown and click would drop the click.
pub const stats: zx.Style = .{
    .transition = .raw("opacity 0.15s ease"),
    .flex = .number(1),
    .display = .flex,
    .flex_wrap = .wrap,
    .justify_content = .center,
    .gap = .rem2(0.25, 1.5),
    .min_width = .px(0),
    .nest = &.{
        .{ max_700, .{
            .grid_column = .raw("1 / -1"),
            .justify_content = .space_between,
            .gap = .rem2(0.25, 1),
            .padding = .raw("0.4rem 0.25rem 0"),
            .border_top = .raw("1px solid var(--adm-border)"),
        } },
    },
};

pub const alloc: zx.Style = .{
    .transition = .raw("opacity 0.15s ease"),
    .padding = .raw("0.6rem 1rem 0.7rem"),
    .border_top = .raw("1px solid var(--adm-border)"),
    .max_height = .vh(30),
    .overflow_y = .auto,
    .nest = &.{
        .{ max_700, .{ .padding = .raw("0.5rem 0.75rem 0.6rem") } },
    },
};

pub const card: zx.Style = .{
    .transition = .raw("opacity 0.15s ease"),
    .flex = .number(1),
    .min_height = .px(0),
    .display = .flex,
    .flex_direction = .column,
    .overflow = .hidden,
};

// One bar: week navigation, totals, tools; time allocation expands below.
pub const bar: zx.Style = .{
    .flex = .none,
    .margin_bottom = .rem(0.75),
};

pub const bar_row: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .align_items = .center,
    .gap = .rem2(0.5, 1.5),
    .padding = .rem2(0.4, 0.5),
    .nest = &.{
        // Phones: navigation and tools share the first row, totals get their own.
        .{ max_700, .{
            .display = .grid,
            .grid_template_columns = .raw("minmax(0, 1fr) auto"),
            .gap = .rem2(0.4, 0.5),
        } },
    },
};

pub const nav: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.25),
    .nest = &.{
        .{ max_700, .{ .min_width = .px(0) } },
    },
};

pub const tools: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.25),
    .margin_left = .auto,
    .nest = &.{
        .{ max_700, .{ .grid_column = .number(2), .grid_row = .number(1), .margin_left = .px(0) } },
    },
};

pub const range: zx.Style = .{
    .margin_left = .rem(0.5),
    .font_weight = .number(600),
    .white_space = .nowrap,
    .nest = &.{
        .{ max_700, .{
            .min_width = .px(0),
            .margin_left = .rem(0.25),
            .overflow = .hidden,
            .text_overflow = .ellipsis,
        } },
    },
};

pub const syncing: zx.Style = .{
    .color = .variable("adm-muted"),
    .transition = .raw("color 0.15s ease"),
};

pub const stat: zx.Style = .{
    .display = .inline_flex,
    .align_items = .baseline,
    .gap = .rem(0.4),
    .white_space = .nowrap,
    .nest = &.{
        .{ "& strong", .{ .font_weight = .number(600), .font_variant_numeric = .tabular_nums } },
        .{ max_700, .{
            .nest = &.{
                .{ "& .kit-hint + strong + .kit-hint", .{ .display = .none } },
            },
        } },
    },
};

pub const expand: zx.Style = .{
    .nest = &.{
        .{ "& .kit-icon", .{ .transition = .raw("transform 0.15s ease"), .transform = .raw("rotate(90deg)") } },
        .{ "&[aria-expanded=\"true\"] .kit-icon", .{ .transform = .raw("rotate(-90deg)") } },
    },
};

pub const alloc_list: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(auto-fill, minmax(22rem, 1fr))"),
    .gap = .rem2(0.4, 2),
    .nest = &.{
        .{ max_700, .{ .grid_template_columns = .raw("minmax(0, 1fr)") } },
    },
};

pub const alloc_row: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("auto minmax(5rem, 9rem) 1fr 4.5rem 2.5rem"),
    .align_items = .center,
    .gap = .rem(0.6),
    .font_size = .px(13),
    .white_space = .nowrap,
    .nest = &.{
        .{ "& .admin-swatch", .{ .margin_top = .px(0) } },
        .{ "& strong", .{
            .font_weight = .number(600),
            .text_align = .right,
            .font_variant_numeric = .tabular_nums,
        } },
        .{ "& .kit-hint", .{ .text_align = .right, .font_variant_numeric = .tabular_nums } },
        .{ max_700, .{
            .grid_template_columns = .raw("auto minmax(0, 1fr) 3rem 3.5rem 2.25rem"),
            .gap = .rem(0.5),
        } },
    },
};

pub const alloc_name: zx.Style = .{
    .overflow = .hidden,
    .text_overflow = .ellipsis,
};

pub const scroll: zx.Style = .{
    .flex = .number(1),
    .min_height = .px(0),
    .overflow = .auto,
    .overscroll_behavior = .contain,
    .extra = "-webkit-overflow-scrolling: touch; ",
};

// Hour rows stretch to the space left; below 16px an hour, the card scrolls.
pub const grid: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("3.25rem repeat(7, minmax(0, 1fr))"),
    .grid_template_rows = .raw("auto auto minmax(calc(var(--cal-hours) * 16px), 1fr)"),
    .height = .percent(100),
    .min_width = .px(760),
};

pub const corner: zx.Style = .{
    .border_bottom = .raw("1px solid var(--adm-border)"),
};

pub const head: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.05),
    .padding = .raw("0.6rem 0.6rem 0.5rem"),
    .border_left = .raw("1px solid var(--adm-border)"),
    .border_bottom = .raw("1px solid var(--adm-border)"),
    .min_width = .px(0),
};

pub const dow: zx.Style = .{
    .color = .variable("adm-muted"),
    .font_size = .px(11),
    .font_weight = .number(500),
    .text_transform = .uppercase,
    .letter_spacing = .em(0.04),
};

pub const date: zx.Style = .{
    .font_weight = .number(600),
    .font_size = .px(15),
};

pub const today: zx.Style = .{
    .nest = &.{
        .{ "& .admin-calendar-date", .{ .color = .variable("adm-accent") } },
    },
};

pub const sum: zx.Style = .{
    .color = .variable("adm-muted"),
    .font_size = .px(11),
    .font_variant_numeric = .tabular_nums,
    .white_space = .nowrap,
    .overflow = .hidden,
    .text_overflow = .ellipsis,
};

pub const allday_label: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .justify_content = .flex_end,
    .padding_right = .rem(0.4),
    .color = .variable("adm-muted"),
    .font_size = .px(10),
};

pub const allday: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .px(2),
    .min_height = .rem(1.75),
    .padding = .px(3),
    .border_left = .raw("1px solid var(--adm-border)"),
    .border_bottom = .raw("1px solid var(--adm-border)"),
    .min_width = .px(0),
};

pub const chip: zx.Style = .{
    .padding = .px2(1, 6),
    .border_radius = .px(4),
    .background = .raw("color-mix(in srgb, var(--c) 22%, var(--adm-surface))"),
    .border_left = .raw("3px solid var(--c)"),
    .font_size = .px(11),
    .font_weight = .number(500),
    .white_space = .nowrap,
    .overflow = .hidden,
    .text_overflow = .ellipsis,
};

pub const gutter: zx.Style = .{
    .position = .relative,
};

// A short event near midnight keeps its minimum height inside the day.
pub const col: zx.Style = .{
    .position = .relative,
    .overflow_x = .visible,
    .overflow_y = .clip,
    .border_left = .raw("1px solid var(--adm-border)"),
    .background = .variable("adm-bg"),
    .min_width = .px(0),
    .after = &.{
        .content = .raw("\"\""),
        .position = .absolute,
        .inset = .px(0),
        .pointer_events = .none,
        .background_image = .raw("linear-gradient(to bottom, var(--adm-border) 1px, transparent 1px)"),
        .background_size = .raw("100% calc(100% / var(--cal-hours))"),
        .opacity = .number(0.7),
    },
};

pub const hour: zx.Style = .{
    .position = .absolute,
    .right = .rem(0.4),
    .transform = .raw("translateY(-50%)"),
    .color = .variable("adm-muted"),
    .font_size = .px(10),
    .font_variant_numeric = .tabular_nums,
};

pub const work: zx.Style = .{
    .position = .absolute,
    .left = .px(0),
    .right = .px(0),
    .background = .variable("adm-surface"),
};

pub const ev: zx.Style = .{
    .position = .absolute,
    .z_index = .number(1),
    .box_sizing = .border_box,
    .display = .flex,
    .flex_direction = .column,
    .min_height = .px(18),
    .padding = .px2(1, 5),
    .border_radius = .px(4),
    .border_left = .raw("3px solid var(--c)"),
    .background = .raw("color-mix(in srgb, var(--c) 18%, var(--adm-surface))"),
    .box_shadow = .raw("0 0 0 1px var(--adm-surface)"),
    .font_size = .px(11),
    .line_height = .number(1.3),
    .overflow = .hidden,
    .cursor = .default,
    .hover = &.{
        .z_index = .number(3),
        .background = .raw("color-mix(in srgb, var(--c) 28%, var(--adm-surface))"),
    },
    .nest = &.{
        // Overflow clips the time, never the title, when an event is squeezed.
        .{ "& > *", .{ .flex_shrink = .number(0) } },
    },
};

pub const ev_free: zx.Style = .{
    .background = .variable("adm-surface"),
    .border = .raw("1px dashed var(--c)"),
    .border_left = .raw("3px solid var(--c)"),
};

pub const ev_short: zx.Style = .{
    .flex_direction = .row,
    .align_items = .center,
    .gap = .rem(0.35),
    .nest = &.{
        .{ "& .admin-calendar-ev-title", .{ .min_width = .px(0), .flex_shrink = .number(1) } },
    },
};

pub const ev_title: zx.Style = .{
    .font_weight = .number(500),
    .white_space = .nowrap,
    .overflow = .hidden,
    .text_overflow = .ellipsis,
};

pub const ev_time: zx.Style = .{
    .flex_shrink = .number(0),
    .color = .variable("adm-muted"),
    .font_variant_numeric = .tabular_nums,
    .white_space = .nowrap,
};

pub const now: zx.Style = .{
    .position = .absolute,
    .left = .px(0),
    .right = .px(0),
    .z_index = .number(2),
    .height = .px(2),
    .background = .variable("adm-err"),
    .pointer_events = .none,
    .before = &.{
        .content = .raw("\"\""),
        .position = .absolute,
        .left = .px(-4),
        .top = .px(-3),
        .width = .px(8),
        .height = .px(8),
        .border_radius = .percent(50),
        .background = .variable("adm-err"),
    },
};

pub const color: zx.Style = .{
    .width = .rem(2.5),
    .height = .px(32),
    .padding = .px(2),
    .cursor = .pointer,
    .flex_shrink = .number(0),
};

pub const source: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("auto minmax(0, 1fr) auto auto auto auto"),
    .align_items = .center,
    .gap = .rem2(0.75, 1),
    .padding = .rem2(0.875, 1.25),
    .border_bottom = .raw("1px solid var(--adm-border)"),
    .last_child = &.{ .border_bottom = .px(0) },
    .nest = &.{
        .{ "& .kit-btn-icon .kit-icon", .{ .pointer_events = .none } },
        .{ max_900, .{
            .grid_template_columns = .raw("auto minmax(0, 1fr)"),
            .nest = &.{
                .{ "& > .admin-check, & > .admin-inline-fields", .{ .grid_column = .number(2) } },
            },
        } },
    },
};

pub const source_name: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.2),
    .min_width = .px(0),
    .nest = &.{
        .{ "& .kit-hint", .{ .overflow = .hidden, .text_overflow = .ellipsis, .white_space = .nowrap } },
    },
};

pub const link: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .justify_content = .space_between,
    .gap = .rem(1),
    .padding = .rem2(0.875, 1.25),
    .border_bottom = .raw("1px solid var(--adm-border)"),
};

pub const new_link: zx.Style = .{
    .background = .variable("adm-accent-soft"),
    .border_bottom = .raw("1px solid var(--adm-border)"),
};

pub const mono: zx.Style = .{
    .font_family = .raw("ui-monospace, SFMono-Regular, Menlo, monospace"),
    .font_size = .px(12),
};
