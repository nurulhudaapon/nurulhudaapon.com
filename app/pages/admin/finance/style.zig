const zx = @import("zx");

const max_700 = "@media (max-width: 700px)";
const max_900 = "@media (max-width: 900px)";
const reduced_motion = "@media (prefers-reduced-motion: reduce)";

pub const glance_label_row: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .justify_content = .space_between,
    .gap = .rem(0.5),
};

pub const glance_peek: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .justify_content = .center,
    .width = .px(28),
    .height = .px(28),
    .margin = .raw("-4px -6px -4px 0"),
    .border = .px(0),
    .border_radius = .px(6),
    .background = .transparent,
    .color = .variable("adm-muted"),
    .cursor = .pointer,
    .disabled = &.{ .cursor = .wait, .opacity = .number(0.7) },
    .hover = &.{ .background = .variable("adm-hover"), .color = .variable("adm-text") },
    .nest = &.{
        .{ "&[aria-pressed=\"true\"]", .{ .color = .variable("adm-text") } },
        .{ "&:disabled .kit-icon", .{ .animation = .raw("adm-spin 0.75s linear infinite") } },
    },
};

pub const glance_value_masked: zx.Style = .{
    .letter_spacing = .em(0.12),
    .color = .variable("adm-muted"),
};

pub const row_stale: zx.Style = .{
    .nest = &.{
        .{ "& > td:not(.admin-finance-table-actions)", .{ .opacity = .number(0.55) } },
    },
};

pub const table_actions: zx.Style = .{
    .width = .percent(1),
    .text_align = .right,
    .white_space = .nowrap,
    .position = .relative,
    .overflow = .visible,
};

pub const row_menu: zx.Style = .{
    .position = .relative,
    .display = .inline_block,
    .text_align = .left,
    .nest = &.{
        .{ "& > summary", .{ .list_style = .none, .cursor = .pointer } },
        .{ "& > summary::-webkit-details-marker", .{ .display = .none } },
        .{ "&[open] > summary", .{ .background = .variable("adm-active") } },
    },
};

pub const btn_done: zx.Style = .{
    .color = .variable("adm-ok"),
    .opacity = .number(1),
    .disabled = &.{ .color = .variable("adm-ok"), .opacity = .number(1) },
};

pub const row_menu_panel: zx.Style = .{
    .position = .absolute,
    .top = .raw("calc(100% + 4px)"),
    .right = .px(0),
    .z_index = .number(40),
    .min_width = .rem(11),
    .padding = .rem(0.25),
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .variable("adm-radius"),
    .background = .variable("adm-surface"),
    .box_shadow = .raw("0 8px 24px color-mix(in srgb, var(--adm-text) 12%, transparent)"),
    .opacity = .number(1),
    .color = .variable("adm-text"),
    .nest = &.{
        .{ "& form", .{ .margin = .px(0) } },
    },
};

pub const row_menu_item: zx.Style = .{
    .display = .block,
    .width = .percent(100),
    .padding = .rem2(0.5, 0.75),
    .border = .px(0),
    .border_radius = .raw("calc(var(--adm-radius) - 2px)"),
    .background = .transparent,
    .color = .variable("adm-text"),
    .font = .inherit,
    .font_size = .px(13),
    .text_align = .left,
    .text_decoration = .none,
    .cursor = .pointer,
    .hover = &.{ .background = .variable("adm-hover") },
};

pub const row_menu_danger: zx.Style = .{
    .color = .variable("adm-err"),
};

pub const row_menu_meta: zx.Style = .{
    .display = .block,
    .padding = .rem2(0.5, 0.75),
    .color = .variable("adm-muted"),
    .font_size = .px(12),
};

pub const nowrap: zx.Style = .{};

pub const gain: zx.Style = .{
    .color = .variable("adm-ok"),
    .nest = &.{
        .{ "& .admin-finance-pnl-pct", .{ .background = .variable("adm-ok-soft"), .color = .variable("adm-ok") } },
    },
};

pub const loss: zx.Style = .{
    .color = .variable("adm-err"),
    .nest = &.{
        .{ "& .admin-finance-pnl-pct", .{ .background = .variable("adm-err-soft"), .color = .variable("adm-err") } },
    },
};

pub const pnl_pct: zx.Style = .{
    .display = .inline_block,
    .margin_left = .rem(0.375),
    .padding = .rem2(0.0625, 0.375),
    .border_radius = .px(999),
    .background = .variable("adm-active"),
    .color = .variable("adm-muted"),
    .font_size = .px(11),
    .font_weight = .number(500),
    .vertical_align = .px(1),
};

pub const nav: zx.Style = .{
    .display = .inline_flex,
    .flex_wrap = .nowrap,
    .align_items = .center,
    .gap = .rem(0.375),
    .min_width = .px(0),
    .max_width = .percent(100),
};

pub const lead: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .justify_content = .center,
    .width = .px(36),
    .min_height = .px(36),
    .flex_shrink = .number(0),
    .nest = &.{
        .{ max_700, .{
            .width = .px(30),
            .min_height = .px(30),
            .nest = &.{
                .{ "& .kit-btn-icon", .{ .width = .px(28), .height = .px(28) } },
            },
        } },
    },
};

pub const nav_group: zx.Style = .{
    .nest = &.{
        .{ "& .kit-btn[aria-current]", .{ .background = .variable("kit-accent"), .color = .variable("kit-accent-foreground") } },
    },
};

pub const kpis: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(3, minmax(0, 1fr))"),
    .gap = .rem(1),
    .margin_bottom = .rem(1),
    .min_height = .rem(8.25),
    .nest = &.{
        .{ "& .admin-glance", .{ .padding = .rem(1.25) } },
        .{ "& .admin-glance-value", .{ .font_size = .rem(1.75), .margin = .rem2(0.25, 0), .line_height = .rem(2.625) } },
        .{ max_900, .{ .grid_template_columns = .fr(1) } },
    },
};

pub const kpi: zx.Style = .{
    .background = .variable("adm-surface"),
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .variable("adm-radius"),
    .padding = .rem(1.25),
    .nest = &.{
        .{ "& .kit-hint", .{ .min_height = .rem(1.25), .line_height = .rem(1.25) } },
    },
};

pub const kpi_val: zx.Style = .{
    .font_weight = .number(600),
    .letter_spacing = .em(-0.02),
    .margin = .rem2(0.25, 0),
    .min_height = .rem(2.625),
    .line_height = .rem(2.625),
    .font_size = .rem(1.35),
};

// Portfolio: the hidable net worth card, then the streamed pair of KPIs.
pub const kpis_split: zx.Style = .{
    .grid_template_columns = .raw("minmax(0, 1fr) minmax(0, 2fr)"),
    .nest = &.{
        .{ max_900, .{ .grid_template_columns = .fr(1) } },
    },
};

pub const kpis_pair: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(2, minmax(0, 1fr))"),
    .gap = .rem(1),
    .height = .percent(100),
    .nest = &.{
        .{ max_900, .{ .grid_template_columns = .fr(1) } },
    },
};

pub const conc: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(auto-fit, minmax(14rem, 1fr))"),
    .gap = .rem(1.5),
};

pub const buys: zx.Style = .{
    .margin_top = .rem(1),
};

pub const buy_err: zx.Style = .{
    .margin = .raw("0.5rem 0 0"),
};

// Bulk cash balance update.
pub const cash_input: zx.Style = .{
    .width = .rem(10),
    .max_width = .percent(100),
};

pub const cash_foot: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .align_items = .center,
    .justify_content = .flex_end,
    .gap = .rem(0.75),
    .padding = .rem2(0.75, 1.25),
    .border_top = .raw("1px solid var(--adm-border)"),
};

pub const alloc: zx.Style = .{
    .margin_bottom = .rem(1),
};

pub const alloc_body: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("180px minmax(0, 1fr)"),
    .gap = .rem2(1.5, 2),
    .align_items = .center,
    .padding = .rem(1.25),
    .min_height = .rem(19.25),
    .nest = &.{
        .{ max_900, .{ .grid_template_columns = .fr(1) } },
    },
};

pub const donut: zx.Style = .{
    .position = .relative,
    .width = .px(160),
    .height = .px(160),
    .margin = .raw("0 auto"),
    .nest = &.{
        .{ "& > svg", .{ .width = .percent(100), .height = .percent(100) } },
        .{ max_900, .{ .width = .px(140), .height = .px(140) } },
    },
};

pub const donut_seg: zx.Style = .{
    .fill = .none,
    .stroke_width = .number(18),
};

pub const donut_mid: zx.Style = .{
    .position = .absolute,
    .inset = .px(0),
    .display = .flex,
    .flex_direction = .column,
    .align_items = .center,
    .justify_content = .center,
    .pointer_events = .none,
};

pub const donut_val: zx.Style = .{
    .font_size = .rem(1.15),
    .font_weight = .number(600),
    .letter_spacing = .em(-0.02),
    .font_variant_numeric = .tabular_nums,
};

pub const split: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("1fr 1fr"),
    .gap = .rem(1),
    .align_items = .start,
    .nest = &.{
        .{ max_900, .{ .grid_template_columns = .fr(1) } },
    },
};

pub const accts: zx.Style = .{
    .background = .variable("adm-surface"),
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .variable("adm-radius"),
    .padding = .rem(1.25),
};

pub const acct: zx.Style = .{
    .display = .flex,
    .justify_content = .space_between,
    .gap = .rem(1),
    .padding = .rem2(0.75, 0),
    .nest = &.{
        .{ "& + .admin-finance-acct", .{ .border_top = .raw("1px solid var(--adm-border)") } },
        .{ "& + .admin-finance-acct-group", .{ .border_top = .raw("1px solid var(--adm-border)") } },
    },
};

pub const acct_group: zx.Style = .{
    .nest = &.{
        .{ "& + .admin-finance-acct, & + .admin-finance-acct-group", .{ .border_top = .raw("1px solid var(--adm-border)") } },
    },
};

pub const acct_toggle: zx.Style = .{
    .width = .percent(100),
    .align_items = .center,
    .border = .px(0),
    .background = .none,
    .color = .inherit,
    .font = .inherit,
    .text_align = .left,
    .cursor = .pointer,
    .nest = &.{
        .{ "&[aria-busy=\"true\"]", .{ .cursor = .wait } },
        .{ "&:hover .admin-finance-acct-name .kit-icon", .{ .color = .variable("adm-text") } },
        .{ "&[aria-busy=\"true\"] .admin-finance-acct-name .kit-icon", .{ .animation = .raw("adm-spin 0.75s linear infinite") } },
    },
};

pub const acct_main: zx.Style = .{
    .flex = .raw("1 1 auto"),
    .min_width = .px(0),
    .nest = &.{
        .{ "& > span", .{ .display = .block } },
        .{ "& > .admin-finance-acct-name", .{ .display = .flex, .align_items = .center, .gap = .rem(0.25) } },
    },
};

pub const acct_name: zx.Style = .{
    .nest = &.{
        .{ "& .kit-icon", .{ .color = .variable("adm-muted"), .transition = .raw("transform 0.15s ease") } },
    },
};

pub const acct_group_open: zx.Style = .{
    .nest = &.{
        .{ "& .admin-finance-acct-name .kit-icon", .{ .transform = .raw("rotate(90deg)") } },
    },
};

pub const acct_children: zx.Style = .{
    .margin = .raw("0 0 0.75rem 0.75rem"),
    .padding_left = .rem(0.75),
    .border_left = .raw("2px solid var(--adm-border)"),
    .nest = &.{
        .{ "& .admin-finance-acct", .{ .padding = .rem2(0.5, 0) } },
    },
};

pub const flash_slot: zx.Style = .{};

pub const acct_vals: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .align_items = .flex_end,
    .gap = .rem(0.125),
    .font_variant_numeric = .tabular_nums,
    .nest = &.{
        .{ max_900, .{ .align_items = .flex_start } },
    },
};

pub const alloc_list: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.85),
    .min_width = .px(0),
};

pub const alloc_pad: zx.Style = .{
    .padding = .rem(1.25),
};

pub const alloc_row: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("minmax(7rem, 9rem) 1fr minmax(5.5rem, 7rem)"),
    .gap = .rem2(0.75, 1),
    .align_items = .center,
    .nest = &.{
        .{ max_900, .{ .grid_template_columns = .fr(1) } },
    },
};

pub const alloc_meta: zx.Style = .{
    .display = .flex,
    .align_items = .flex_start,
    .gap = .rem(0.55),
    .min_width = .px(0),
    .nest = &.{
        .{ "& > div", .{
            .display = .flex,
            .flex_direction = .column,
            .gap = .rem(0.125),
            .min_width = .px(0),
        } },
    },
};

pub const bars: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.375),
};

pub const bar_tgt: zx.Style = .{
    .height = .px(4),
    .opacity = .number(0.7),
};

pub const fill_tgt: zx.Style = .{
    .background = .variable("adm-accent"),
};

pub const pcts: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .align_items = .flex_end,
    .gap = .rem(0.125),
    .font_variant_numeric = .tabular_nums,
    .nest = &.{
        .{ max_900, .{ .align_items = .flex_start } },
    },
};

pub const invest_grid: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(2, minmax(0, 1fr))"),
    .gap = .rem2(0.75, 1),
    .nest = &.{
        .{ max_900, .{ .grid_template_columns = .fr(1) } },
    },
};

pub const link_plain: zx.Style = .{
    .color = .inherit,
    .text_decoration = .none,
    .hover = &.{ .text_decoration = .underline, .text_underline_offset = .px(2) },
};

pub const pill_warn: zx.Style = .{
    .margin_left = .rem(0.375),
    .background = .variable("adm-accent-soft"),
    .color = .variable("adm-text"),
    .font_size = .px(11),
    .white_space = .nowrap,
};

pub const balance_form: zx.Style = .{
    .margin_top = .rem(0.625),
    .nest = &.{
        .{ "& .kit-input", .{ .min_width = .px(0), .flex = .raw("1 1 auto") } },
    },
};

// Trend chart: one series, so the line takes the link blue and text stays in ink.
pub const trend: zx.Style = .{
    .margin = .px(0),
};

// Both tab panes share one cell, so the card keeps the taller one's height.
pub const tab_panes: zx.Style = .{
    .display = .grid,
    .nest = &.{
        .{ "& > *", .{ .grid_area = .raw("1 / 1"), .min_width = .px(0) } },
        .{ "& > [aria-hidden=\"true\"]", .{ .visibility = .hidden } },
    },
};

pub const trend_pane: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .justify_content = .center,
};

pub const alloc_more: zx.Style = .{
    .align_self = .flex_end,
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.125),
    .height = .px(24),
    .padding = .raw("0 0.375rem 0 0.5rem"),
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .px(999),
    .background = .variable("adm-surface"),
    .color = .variable("adm-muted"),
    .font = .inherit,
    .font_size = .px(12),
    .font_variant_numeric = .tabular_nums,
    .cursor = .pointer,
    .hover = &.{ .color = .variable("adm-text"), .background = .variable("adm-hover") },
    .nest = &.{
        .{ "&[aria-expanded=\"true\"]", .{ .padding = .rem2(0, 0.25) } },
        .{ "& .kit-icon", .{ .transform = .raw("rotate(90deg)"), .transition = .raw("transform 0.15s ease") } },
        .{ "&[aria-expanded=\"true\"] .kit-icon", .{ .transform = .raw("rotate(-90deg)") } },
    },
};

pub const trend_change: zx.Style = .{
    .margin = .raw("0 0 0.75rem"),
    .font_weight = .number(500),
    .font_variant_numeric = .tabular_nums,
    .line_height = .number(1.5),
    .min_height = .em(1.5),
};

pub const trend_skel_line: zx.Style = .{
    .fill = .none,
    .stroke = .variable("adm-active"),
    .stroke_width = .number(2),
    .stroke_linecap = .round,
    .vector_effect = .non_scaling_stroke,
    .animation = .raw("adm-pulse 1.4s ease-in-out infinite"),
    .nest = &.{
        .{ reduced_motion, .{ .animation = .none } },
    },
};

pub const fade: zx.Style = .{
    .animation = .raw("adm-fade-in 0.25s ease-out"),
    .nest = &.{
        .{ reduced_motion, .{ .animation = .none } },
    },
};

pub const trend_line: zx.Style = .{
    .animation = .raw("adm-fade-in 0.25s ease-out"),
    .fill = .none,
    .stroke = .variable("adm-link"),
    .stroke_width = .number(2),
    .stroke_linejoin = .round,
    .stroke_linecap = .round,
    .vector_effect = .non_scaling_stroke,
    .nest = &.{
        .{ reduced_motion, .{ .animation = .none } },
    },
};

pub const trend_area: zx.Style = .{
    .animation = .raw("adm-fade-in 0.25s ease-out"),
    .fill = .variable("adm-link"),
    .opacity = .number(0.1),
    .nest = &.{
        .{ reduced_motion, .{ .animation = .none } },
    },
};

pub const trend_end: zx.Style = .{
    .animation = .raw("adm-fade-in 0.25s ease-out"),
    .fill = .variable("adm-link"),
    .stroke = .variable("adm-surface"),
    .stroke_width = .number(2),
    .nest = &.{
        .{ reduced_motion, .{ .animation = .none } },
    },
};

pub const trend_scale: zx.Style = .{
    .align_items = .center,
    .min_height = .px(18),
    .line_height = .px(18),
    .display = .flex,
    .justify_content = .space_between,
    .color = .variable("adm-muted"),
    .font_size = .px(12),
    .font_variant_numeric = .tabular_nums,
    .margin_bottom = .rem(0.25),
    .nest = &.{
        .{ "& > span:not(.admin-skel)", .{ .animation = .raw("adm-fade-in 0.25s ease-out") } },
        .{ reduced_motion, .{
            .nest = &.{
                .{ "& > span", .{ .animation = .none } },
            },
        } },
    },
};

pub const trend_axis: zx.Style = .{
    .align_items = .center,
    .min_height = .px(18),
    .line_height = .px(18),
    .display = .flex,
    .justify_content = .space_between,
    .color = .variable("adm-muted"),
    .font_size = .px(12),
    .font_variant_numeric = .tabular_nums,
    .margin_top = .rem(0.375),
    .nest = &.{
        .{ "& > span:not(.admin-skel)", .{ .animation = .raw("adm-fade-in 0.25s ease-out") } },
        .{ reduced_motion, .{
            .nest = &.{
                .{ "& > span", .{ .animation = .none } },
            },
        } },
    },
};

pub const trend_svg: zx.Style = .{
    .display = .block,
    .width = .percent(100),
    .height = .px(160),
    .overflow = .visible,
};

pub const trend_base: zx.Style = .{
    .stroke = .variable("adm-border"),
    .stroke_width = .number(1),
    .vector_effect = .non_scaling_stroke,
};

pub const trend_hit: zx.Style = .{
    .nest = &.{
        .{ "& > rect", .{ .fill = .transparent } },
        .{ "&:hover .admin-finance-trend-guide, &:hover .admin-finance-trend-dot, &:hover .admin-finance-trend-tip", .{ .visibility = .visible } },
    },
};

pub const trend_guide: zx.Style = .{
    .visibility = .hidden,
    .pointer_events = .none,
    .stroke = .variable("adm-border-strong"),
    .stroke_width = .number(1),
    .vector_effect = .non_scaling_stroke,
};

pub const trend_dot: zx.Style = .{
    .visibility = .hidden,
    .pointer_events = .none,
    .fill = .variable("adm-link"),
    .stroke = .variable("adm-surface"),
    .stroke_width = .number(2),
};

// The surface-colored stroke is a halo that keeps the label readable over the line.
pub const trend_tip: zx.Style = .{
    .visibility = .hidden,
    .pointer_events = .none,
    .fill = .variable("adm-text"),
    .font_size = .px(12),
    .font_weight = .number(500),
    .font_variant_numeric = .tabular_nums,
    .paint_order = .stroke,
    .stroke = .variable("adm-surface"),
    .stroke_width = .px(4),
    .stroke_linejoin = .round,
};

pub const trend_tip_date: zx.Style = .{
    .fill = .variable("adm-muted"),
    .font_weight = .number(400),
};

pub const trend_empty: zx.Style = .{
    .margin = .px(0),
};
