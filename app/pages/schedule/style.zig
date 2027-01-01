const zx = @import("zx");

const dark = "@media (prefers-color-scheme: dark)";

// Schedule
pub const content: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(1.5),
    .min_width = .px(0),
};

pub const intro: zx.Style = .{
    .font_size = .rem(1.125),
    .color = .variable("color-text-secondary"),
    .margin = .px(0),
};

// Lets the scrollable day strip shrink inside the page grid.
pub const page: zx.Style = .{
    .min_width = .px(0),
};

pub const picker: zx.Style = .{
    .min_width = .px(0),
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(1.25),
};

pub const meta: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .align_items = .center,
    .justify_content = .space_between,
    .gap = .rem2(0.5, 1),
};

pub const zone: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.5),
    .margin = .px(0),
    .font_size = .rem(0.9375),
    .color = .variable("color-text-secondary"),
    .nest = &.{
        .{ "& svg", .{ .flex_shrink = .number(0), .color = .variable("color-link") } },
        .{ "& strong", .{ .font_weight = .number(600), .color = .variable("color-text") } },
    },
};

pub const tz: zx.Style = .{
    .margin = .px(0),
    .font_size = .rem(0.875),
    .color = .variable("color-text-muted"),
};

pub const empty: zx.Style = .{
    .margin = .px(0),
    .font_size = .rem(0.875),
    .color = .variable("color-text-muted"),
    .nest = &.{
        .{ "& a", .{ .text_decoration = .underline } },
    },
};

pub const flash: zx.Style = .{
    .margin = .px(0),
    .padding = .rem2(0.75, 1),
    .border_radius = .rem(0.5),
    .font_size = .rem(0.875),
    .color = .hex(0x991b1b),
    .background = .raw("color-mix(in srgb, #ef4444 10%, transparent)"),
    .border = .raw("1px solid color-mix(in srgb, #ef4444 30%, transparent)"),
    .nest = &.{
        .{ dark, .{
            .color = .hex(0xfecaca),
            .background = .raw("color-mix(in srgb, #ef4444 16%, transparent)"),
        } },
    },
};

pub const days: zx.Style = .{
    .display = .flex,
    .gap = .rem(0.5),
    .overflow_x = .auto,
    .padding_bottom = .rem(0.25),
    .scroll_snap_type = .raw("x proximity"),
};

pub const day: zx.Style = .{
    .font = .inherit,
    .color = .inherit,
    .background = .none,
    .cursor = .pointer,
    .flex = .raw("0 0 4.25rem"),
    .display = .flex,
    .flex_direction = .column,
    .align_items = .center,
    .gap = .rem(0.125),
    .padding = .rem2(0.5, 0.25),
    .border = .raw("1px solid var(--color-border)"),
    .border_radius = .rem(0.5),
    .text_decoration = .none,
    .scroll_snap_align = .start,
    .transition = .raw("background-color 0.15s ease, border-color 0.15s ease"),
    .disabled = &.{ .opacity = .number(0.6), .cursor = .progress },
    .hover = &.{ .background = .variable("color-nav") },
    .nest = &.{
        // event.value() reads the click target, so it must be the button.
        .{ "& > *", .{ .pointer_events = .none } },
    },
};

pub const slot: zx.Style = .{
    .font = .inherit,
    .color = .inherit,
    .background = .none,
    .cursor = .pointer,
    .display = .flex,
    .align_items = .center,
    .justify_content = .center,
    .height = .rem(2.5),
    .border = .raw("1px solid color-mix(in srgb, #3b82f6 35%, var(--color-border))"),
    .border_radius = .rem(0.375),
    .font_size = .rem(0.875),
    .font_weight = .number(500),
    .text_decoration = .none,
    .transition = .raw("background-color 0.15s ease"),
    .disabled = &.{ .opacity = .number(0.6), .cursor = .progress },
    .hover = &.{ .background = .variable("color-nav") },
    .nest = &.{
        .{ "& > *", .{ .pointer_events = .none } },
    },
};

pub const day_selected: zx.Style = .{
    .border_color = .hex(0x3b82f6),
    .background = .raw("color-mix(in srgb, #3b82f6 10%, transparent)"),
};

pub const day_full: zx.Style = .{
    .opacity = .number(0.5),
};

pub const day_weekday: zx.Style = .{
    .font_size = .rem(0.75),
    .color = .variable("color-text-secondary"),
};

pub const day_month: zx.Style = .{
    .font_size = .rem(0.75),
    .color = .variable("color-text-secondary"),
};

pub const day_date: zx.Style = .{
    .font_size = .rem(1.25),
    .font_weight = .number(600),
    .line_height = .number(1.2),
};

pub const day_count: zx.Style = .{
    .font_size = .rem(0.6875),
    .color = .variable("color-text-muted"),
};

pub const slots: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(auto-fill, minmax(6rem, 1fr))"),
    .gap = .rem(0.5),
    .nest = &.{
        .{ "& .schedule-empty", .{ .grid_column = .raw("1 / -1") } },
    },
};

pub const slot_selected: zx.Style = .{
    .background = .hex(0x3b82f6),
    .border_color = .hex(0x3b82f6),
    .color = .hex(0xffffff),
    .hover = &.{ .background = .hex(0x2563eb) },
};

pub const form: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.75),
    .padding = .rem(1),
    .border = .raw("1px solid color-mix(in srgb, #3b82f6 35%, var(--color-border))"),
    .border_radius = .rem(0.5),
    .scroll_margin_top = .rem(1),
    .nest = &.{
        .{ "& .ask-submit:disabled", .{ .opacity = .number(0.6), .cursor = .progress } },
    },
};

pub const form_hidden: zx.Style = .{
    .display = .none,
};

pub const form_when: zx.Style = .{
    .margin = .px(0),
    .font_weight = .number(600),
};

pub const label: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.25),
    .font_size = .rem(0.875),
    .color = .variable("color-text-secondary"),
};

pub const input: zx.Style = .{
    .display = .block,
    .width = .percent(100),
    .padding = .rem2(0.5, 0.75),
    .border_radius = .rem(0.375),
    .border = .raw("1px solid var(--color-border)"),
    .background = .variable("background"),
    .color = .variable("color-text"),
    .font = .inherit,
    .font_size = .rem(1),
    .line_height = .number(1.5),
    .resize = .vertical,
    .disabled = &.{ .opacity = .number(0.6), .cursor = .progress },
    .focus = &.{ .outline = .raw("2px solid #3b82f6"), .outline_offset = .px(1) },
};

pub const form_actions: zx.Style = .{
    .display = .flex,
    .justify_content = .flex_end,
};

pub const done: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .align_items = .flex_start,
    .gap = .rem(1),
};

pub const back: zx.Style = .{
    .font_size = .rem(0.875),
    .text_decoration = .underline,
};

// Server-rendered times wait for the browser's zone; shown anyway if it never loads.
pub const tz_pending: zx.Style = .{
    .visibility = .hidden,
    .animation = .raw("tz-reveal 0s 2s forwards"),
};

// Meeting
pub const meeting_head: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .align_items = .flex_start,
    .gap = .rem(0.5),
};

pub const meeting_title: zx.Style = .{
    .margin = .px(0),
    .font_size = .rem(1.75),
    .font_weight = .number(600),
    .color = .variable("color-text"),
    .overflow_wrap = .anywhere,
};

pub const meeting_status: zx.Style = .{
    .font_size = .rem(0.75),
    .font_weight = .number(500),
    .padding = .rem2(0.125, 0.5),
    .border_radius = .px(999),
    .color = .variable("color-text-muted"),
    .border = .raw("1px solid var(--color-border)"),
};

pub const meeting_status_confirmed: zx.Style = .{
    .color = .hex(0x166534),
    .border_color = .raw("color-mix(in srgb, #22c55e 40%, transparent)"),
    .background = .raw("color-mix(in srgb, #22c55e 12%, transparent)"),
    .nest = &.{
        .{ dark, .{ .color = .hex(0xbbf7d0) } },
    },
};

pub const meeting_status_cancelled: zx.Style = .{
    .color = .hex(0x991b1b),
    .border_color = .raw("color-mix(in srgb, #ef4444 40%, transparent)"),
    .background = .raw("color-mix(in srgb, #ef4444 10%, transparent)"),
    .nest = &.{
        .{ dark, .{ .color = .hex(0xfecaca) } },
    },
};

pub const meeting_when: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.25),
    .margin = .px(0),
};

pub const meeting_when_main: zx.Style = .{
    .font_size = .rem(1.125),
    .font_weight = .number(500),
    .color = .variable("color-text"),
};

pub const meeting_when_sub: zx.Style = .{
    .font_size = .rem(0.875),
    .color = .variable("color-text-muted"),
};

pub const meeting_facts: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .gap = .rem2(1, 2.5),
    .margin = .px(0),
    .nest = &.{
        .{ "& dt", .{ .font_size = .rem(0.75), .color = .variable("color-text-muted") } },
        .{ "& dd", .{ .margin = .raw("0.125rem 0 0"), .color = .variable("color-text") } },
    },
};

pub const meeting_notes: zx.Style = .{
    .nest = &.{
        .{ "& h2", .{
            .margin = .raw("0 0 0.375rem"),
            .font_size = .rem(0.875),
            .font_weight = .number(600),
            .color = .variable("color-text"),
        } },
        .{ "& p", .{
            .margin = .px(0),
            .color = .variable("color-text-secondary"),
            .line_height = .number(1.6),
            .white_space = .pre_wrap,
            .overflow_wrap = .anywhere,
        } },
    },
};
