const zx = @import("zx");

const max_1000 = "@media (max-width: 1000px)";
const max_700 = "@media (max-width: 700px)";
const max_900 = "@media (max-width: 900px)";
const dark = "@media (prefers-color-scheme: dark)";
const reduced_motion = "@media (prefers-reduced-motion: reduce)";

pub const root: zx.Style = .{
    .vars = &.{
        .{ "adm-bg", .variable("kit-background") },
        .{ "adm-surface", .variable("kit-card") },
        .{ "adm-border", .variable("kit-border") },
        .{ "adm-border-strong", .variable("kit-input") },
        .{ "adm-text", .variable("kit-foreground") },
        .{ "adm-muted", .variable("kit-muted-foreground") },
        .{ "adm-hover", .variable("kit-muted") },
        .{ "adm-active", .variable("kit-accent") },
        .{ "adm-accent", .hex(0xf6821f) },
        .{ "adm-accent-soft", .raw("color-mix(in srgb, var(--adm-accent) 12%, var(--kit-card))") },
        .{ "adm-ok", .variable("kit-success") },
        .{ "adm-ok-soft", .raw("color-mix(in srgb, var(--kit-success) 10%, var(--kit-card))") },
        .{ "adm-err", .variable("kit-destructive") },
        .{ "adm-err-soft", .raw("color-mix(in srgb, var(--kit-destructive) 10%, var(--kit-card))") },
        .{ "adm-link", .hex(0x2563eb) },
        .{ "adm-radius", .variable("kit-radius") },
    },
    .nest = &.{
        .{ dark, .{
            .vars = &.{
                .{ "adm-link", .hex(0x60a5fa) },
            },
        } },
    },
};

pub const rules: []const zx.style.Nested = &.{
    // Only .kit-content (or a pane inside it) scrolls; the site's rules force a scrollbar on <html>.
    .{ "html:has(body.admin-body)", .{ .overflow = .hidden, .scrollbar_gutter = .auto } },
    .{ ".kit-shell", .{ .height = .dvh(100) } },
    .{ ".kit-main", .{ .height = .dvh(100) } },
    .{ ".kit-count", .{ .background = .variable("adm-accent"), .color = .hex(0xffffff) } },
    .{ ".kit-badge.is-primary", .{
        .vars = &.{
            .{ "kit-tone", .variable("adm-accent") },
        },
    } },
    .{ ".kit-tab.is-active", .{ .border_bottom_color = .variable("adm-accent") } },
    .{ ".kit-content", .{
        .flex = .number(1),
        .min_height = .px(0),
        .overflow_y = .auto,
        .scrollbar_gutter = .stable,
        .overscroll_behavior = .contain,
        .max_width = .none,
        .padding = .raw("2rem 2rem 3rem"),
    } },
    .{ ".kit-content > *", .{ .width = .percent(100), .max_width = .px(1120), .margin_inline = .auto } },
    // Pages that fill the viewport and scroll inside their own panes.
    .{ ".kit-content:has(.admin-page-fill)", .{
        .display = .flex,
        .flex_direction = .column,
        .overflow = .hidden,
        .padding_bottom = .rem(1.5),
    } },
    .{ max_900, .{ .nest = &.{.{ ".kit-content", .{ .padding = .raw("1.25rem 1rem 2rem") } }} } },
    .{ max_900, .{ .nest = &.{.{ ".kit-content:has(.admin-page-fill)", .{ .padding_bottom = .rem(1) } }} } },
    .{ "@keyframes adm-spin", .{ .nest = &.{
        .{ "to", .{ .transform = .raw("rotate(360deg)") } },
    } } },
    .{ ".kit-table tbody tr:hover", .{ .background = .variable("adm-hover") } },
    .{ ".kit-table tbody tr:has(.admin-finance-row-menu[open])", .{ .position = .relative, .z_index = .number(5) } },
    // overflow-x:auto forces overflow-y to compute as auto and clips menus; lift while open
    .{ ".kit-table-wrap:has(.admin-finance-row-menu[open])", .{ .overflow = .visible } },
    .{ ".kit-table .admin-finance-nowrap", .{ .white_space = .nowrap } },
    .{ ".kit-shell:has(.admin-posts-slug-root) .kit-topbar", .{ .display = .none } },
    .{ ".kit-content:has(.admin-posts-slug-root)", .{ .padding = .px(0) } },
    .{ ".kit-content:has(.admin-posts-slug-root) > *", .{ .max_width = .none } },
    .{ "@keyframes adm-pulse", .{ .nest = &.{
        .{ "50%", .{ .opacity = .number(0.45) } },
    } } },
    .{ "@keyframes adm-fade-in", .{ .nest = &.{
        .{ "from", .{ .opacity = .number(0) } },
    } } },
    // The week fills the content area: full width, and through .adm-page-fill exactly the height left under the top bar, so the page never scrolls. A window too short for the hours scrolls inside the calendar card.
    .{ ".kit-content:has(.admin-calendar-page) > *", .{ .max_width = .none } },
};

pub const body: zx.Style = .{
    .nest = &.{
        .{ "body&", .{
            .display = .block,
            .height = .dvh(100),
            .overflow = .hidden,
            .background = .variable("adm-bg"),
            .color = .variable("adm-text"),
            .font_size = .px(14),
            .line_height = .number(1.5),
        } },
    },
};

pub const topbar_link: zx.Style = .{
    .font_weight = .number(500),
    .hover = &.{ .color = .variable("adm-muted") },
    .nest = &.{
        .{ max_900, .{ .display = .none } },
    },
};

pub const user: zx.Style = .{
    .display = .inline_flex,
    .color = .variable("adm-muted"),
};

pub const page_fill: zx.Style = .{
    .flex = .number(1),
    .min_height = .px(0),
    .display = .flex,
    .flex_direction = .column,
};

pub const scroll: zx.Style = .{
    .flex = .number(1),
    .min_height = .px(0),
    .overflow = .auto,
    .overscroll_behavior = .contain,
};

pub const home_title: zx.Style = .{
    .margin = .raw("1.5rem 0 1.75rem"),
    .text_align = .center,
    .font_size = .rem(2),
    .font_weight = .number(600),
    .letter_spacing = .em(-0.02),
};

pub const home_glance: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(3, minmax(0, 1fr))"),
    .gap = .rem(0.75),
    .margin_bottom = .rem(2),
    .nest = &.{
        .{ max_1000, .{ .grid_template_columns = .fr(1) } },
    },
};

pub const glance: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.2),
    .padding = .rem2(1, 1.125),
    .background = .variable("adm-surface"),
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .variable("adm-radius"),
    .color = .inherit,
    .text_decoration = .none,
    .nest = &.{
        .{ "a&:hover", .{ .border_color = .variable("adm-border-strong"), .background = .variable("adm-hover") } },
    },
};

pub const glance_label: zx.Style = .{
    .color = .variable("adm-muted"),
    .font_size = .px(12),
    .font_weight = .number(500),
    .text_transform = .uppercase,
    .letter_spacing = .em(0.04),
};

pub const glance_value: zx.Style = .{
    .font_size = .rem(1.25),
    .font_weight = .number(600),
    .letter_spacing = .em(-0.02),
    .font_variant_numeric = .tabular_nums,
};

pub const glance_sub: zx.Style = .{
    .color = .variable("adm-muted"),
    .font_size = .px(13),
    .hover = &.{ .color = .variable("adm-text") },
};

pub const columns: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(2, minmax(0, 1fr))"),
    .gap = .rem(2),
    .nest = &.{
        .{ max_1000, .{ .grid_template_columns = .fr(1) } },
    },
};

pub const column_head: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.5),
    .padding_bottom = .rem(0.75),
    .color = .variable("adm-muted"),
    .hover = &.{ .color = .variable("adm-text") },
};

pub const pill: zx.Style = .{
    .padding = .px2(0, 7),
    .border_radius = .px(999),
    .background = .variable("adm-active"),
    .color = .variable("adm-muted"),
    .font_size = .px(12),
    .line_height = .px(20),
};

pub const row: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.75),
    .padding = .rem2(0.875, 0.25),
    .border_bottom = .raw("1px solid var(--adm-border)"),
    .nest = &.{
        .{ "&:hover .admin-row-title", .{ .text_decoration = .underline, .text_underline_offset = .px(3) } },
        .{ "& .kit-icon", .{ .color = .variable("adm-muted") } },
    },
};

pub const row_title: zx.Style = .{
    .font_weight = .number(500),
    .white_space = .nowrap,
    .overflow = .hidden,
    .text_overflow = .ellipsis,
};

pub const row_main: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .min_width = .px(0),
    .flex = .number(1),
};

pub const row_sub: zx.Style = .{
    .color = .variable("adm-muted"),
    .font_size = .px(13),
};

pub const row_aside: zx.Style = .{
    .color = .variable("adm-muted"),
    .font_size = .px(13),
};

pub const list: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .nest = &.{
        .{ "& > .admin-item + .admin-item", .{ .border_top = .raw("1px solid var(--adm-border)") } },
    },
};

pub const item: zx.Style = .{
    .padding = .rem2(1, 1.25),
};

pub const item_head: zx.Style = .{
    .display = .flex,
    .align_items = .flex_start,
    .gap = .rem(1),
};

pub const item_body: zx.Style = .{
    .flex = .number(1),
    .min_width = .px(0),
};

pub const item_title: zx.Style = .{
    .font_weight = .number(500),
    .white_space = .pre_wrap,
    .overflow_wrap = .anywhere,
};

pub const meta: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .align_items = .center,
    .gap = .rem2(0.375, 0.75),
    .margin_top = .rem(0.25),
    .color = .variable("adm-muted"),
    .font_size = .px(13),
    .nest = &.{
        .{ "& a", .{ .min_width = .px(0), .color = .variable("adm-link"), .overflow_wrap = .anywhere } },
    },
};

pub const answer: zx.Style = .{
    .margin_top = .rem(0.75),
    .padding = .rem2(0.625, 0.875),
    .border_left = .raw("2px solid var(--adm-accent)"),
    .background = .variable("adm-bg"),
    .border_radius = .raw("0 6px 6px 0"),
    .white_space = .pre_wrap,
    .overflow_wrap = .anywhere,
};

pub const actions: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .align_items = .center,
    .gap = .rem(0.5),
    .margin_top = .rem(0.75),
    .nest = &.{
        .{ "& details.admin-disclosure[open]", .{ .flex_basis = .percent(100) } },
    },
};

pub const inline_form: zx.Style = .{
    .display = .contents,
};

pub const disclosure: zx.Style = .{
    .nest = &.{
        .{ "details& > summary", .{ .list_style = .none } },
        .{ "details& > summary::-webkit-details-marker", .{ .display = .none } },
        .{ "details&[open] > summary", .{ .background = .variable("adm-active") } },
    },
};

pub const disclosure_panel: zx.Style = .{
    .margin_top = .rem(0.75),
    .padding = .rem(0.875),
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .variable("adm-radius"),
    .background = .variable("adm-bg"),
};

pub const settings: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
};

pub const settings_row: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("240px 1fr"),
    .gap = .rem(1.5),
    .padding = .rem(1.25),
    .nest = &.{
        .{ "& + .admin-settings-row", .{ .border_top = .raw("1px solid var(--adm-border)") } },
        .{ max_700, .{ .grid_template_columns = .fr(1), .gap = .rem(0.75) } },
    },
};

pub const settings_foot: zx.Style = .{
    .display = .flex,
    .justify_content = .flex_end,
    .gap = .rem(0.5),
    .padding = .rem2(1, 1.25),
    .border_top = .raw("1px solid var(--adm-border)"),
    .background = .variable("adm-bg"),
    .border_radius = .raw("0 0 var(--adm-radius) var(--adm-radius)"),
    .nest = &.{
        .{ "& .kit-alert, & .admin-finance-flash-slot", .{ .margin = .raw("0 auto 0 0"), .padding_block = .rem(0.375) } },
    },
};

pub const inline_fields: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .align_items = .center,
    .gap = .rem(0.5),
    .nest = &.{
        .{ "& .kit-input, & .kit-select", .{ .width = .auto } },
    },
};

pub const btn_busy: zx.Style = .{
    .cursor = .wait,
    .nest = &.{
        .{ "& .kit-icon", .{ .animation = .raw("adm-spin 0.75s linear infinite") } },
    },
};

pub const table_title: zx.Style = .{
    .font_weight = .number(500),
    .hover = &.{ .text_decoration = .underline, .text_underline_offset = .px(3) },
    .nest = &.{
        .{ "&.admin-finance-link-plain", .{ .display = .block } },
    },
};

pub const table_sub: zx.Style = .{
    .display = .block,
    .color = .variable("adm-muted"),
    .font_family = .variable("font-mono"),
    .font_size = .px(12),
};

pub const hide_sm: zx.Style = .{
    .nest = &.{
        .{ max_700, .{ .display = .none } },
    },
};

pub const toolbar: zx.Style = .{
    .margin_bottom = .rem(1.25),
    .nest = &.{
        .{ "& .kit-page-title", .{ .margin = .px(0), .flex = .raw("0 0 auto"), .white_space = .nowrap } },
        .{ "& .kit-page-sub", .{ .margin_top = .rem(0.35), .max_width = .rem(40) } },
        .{ max_700, .{
            .nest = &.{
                .{ "& .kit-page-title", .{ .font_size = .rem(1.15) } },
            },
        } },
    },
};

pub const toolbar_main: zx.Style = .{
    .display = .flex,
    .flex_wrap = .nowrap,
    .align_items = .center,
    .gap = .rem2(0.5, 0.75),
};

pub const page_actions: zx.Style = .{
    .display = .flex,
    .flex_wrap = .nowrap,
    .align_items = .center,
    .justify_content = .flex_end,
    .gap = .rem(0.375),
    .margin_left = .auto,
    .flex = .raw("1 1 0"),
    .min_width = .px(0),
    .nest = &.{
        .{ "& .admin-finance-nav-group", .{
            .display = .inline_flex,
            .flex_wrap = .nowrap,
            .align_items = .center,
            .gap = .rem(0.125),
            .padding = .rem(0.125),
            .border = .raw("1px solid var(--adm-border)"),
            .border_radius = .px(8),
            .background = .variable("adm-surface"),
            .min_width = .px(0),
            .overflow_x = .auto,
            .scrollbar_width = .none,
            .extra = "-webkit-overflow-scrolling: touch; ",
        } },
        .{ "& .admin-finance-nav-group::-webkit-scrollbar", .{ .display = .none } },
        .{ max_700, .{
            .nest = &.{
                .{ "& .admin-finance-nav-group .kit-btn", .{ .height = .px(28), .padding = .rem2(0, 0.5), .font_size = .px(12) } },
            },
        } },
        .{ "& .admin-meta", .{ .color = .variable("adm-muted"), .font_size = .px(13), .margin_right = .rem(0.125) } },
    },
};

pub const card_gap: zx.Style = .{
    .margin_bottom = .rem(1),
};

pub const back: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .gap = .rem(0.375),
    .align_self = .flex_start,
    .margin_bottom = .rem(0.75),
    .color = .variable("adm-muted"),
    .hover = &.{ .color = .variable("adm-text") },
};

pub const dialog: zx.Style = .{
    .width = .raw("min(32rem, calc(100vw - 2rem))"),
    .margin = .auto,
    .padding = .px(0),
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .variable("adm-radius"),
    .background = .variable("adm-surface"),
    .color = .variable("adm-text"),
    .box_shadow = .raw("0 20px 50px rgb(0 0 0 / 0.2)"),
    .backdrop = &.{ .background = .raw("rgb(0 0 0 / 0.3)") },
};

pub const dialog_body: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(1),
    .padding = .rem(1.25),
};

pub const dialog_title: zx.Style = .{
    .margin = .px(0),
    .font_size = .px(16),
    .font_weight = .number(600),
};

pub const dialog_list: zx.Style = .{
    .max_height = .rem(12),
    .overflow_y = .auto,
    .margin = .px(0),
    .padding = .rem2(0.5, 0.75),
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .variable("adm-radius"),
    .list_style = .none,
    .font_size = .px(13),
};

pub const dialog_actions: zx.Style = .{
    .display = .flex,
    .justify_content = .flex_end,
    .gap = .rem(0.5),
};

pub const text_err: zx.Style = .{
    .color = .variable("adm-err"),
};

pub const swatch: zx.Style = .{
    .width = .rem(0.55),
    .height = .rem(0.55),
    .border_radius = .px(2),
    .margin_top = .rem(0.35),
    .flex_shrink = .number(0),
};

pub const bar: zx.Style = .{
    .height = .px(8),
    .background = .variable("adm-active"),
    .border_radius = .px(999),
    .overflow = .hidden,
};

pub const fill: zx.Style = .{
    .display = .block,
    .height = .percent(100),
    .border_radius = .inherit,
    .background = .variable("adm-text"),
};

pub const stack_fields: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.75),
};

pub const check: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.5),
    .color = .variable("adm-muted"),
    .font_size = .px(13),
};

pub const card_tabs: zx.Style = .{
    .display = .flex,
    .gap = .rem(1),
};

pub const card_tab: zx.Style = .{
    .padding = .px(0),
    .border = .px(0),
    .background = .none,
    .color = .variable("adm-muted"),
    .font = .inherit,
    .cursor = .pointer,
    .nest = &.{
        .{ "&:hover, &[aria-selected=\"true\"]", .{ .color = .variable("adm-text") } },
    },
};

pub const skel: zx.Style = .{
    .display = .inline_block,
    .max_width = .percent(100),
    .height = .em(0.75),
    .border_radius = .px(4),
    .background = .variable("adm-active"),
    .vertical_align = .middle,
    .animation = .raw("adm-pulse 1.4s ease-in-out infinite"),
    .nest = &.{
        .{ reduced_motion, .{ .animation = .none } },
    },
};

pub const link_button: zx.Style = .{
    .border = .px(0),
    .background = .none,
    .font = .inherit,
    .cursor = .pointer,
};
