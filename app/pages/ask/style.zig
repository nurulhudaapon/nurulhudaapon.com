const zx = @import("zx");

const dark = "@media (prefers-color-scheme: dark)";

pub const submit: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .justify_content = .center,
    .height = .rem(2),
    .min_width = .rem(7),
    .padding = .rem2(0, 1),
    .border_radius = .rem(0.375),
    .border = .raw("1px solid color-mix(in srgb, #3b82f6 25%, var(--color-border))"),
    .background = .variable("background"),
    .color = .variable("color-text"),
    .font = .inherit,
    .font_weight = .number(500),
    .cursor = .pointer,
    .transition = .raw("background-color 0.15s ease"),
    .hover = &.{ .background = .variable("color-nav") },
};

pub const form: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.75),
    .nest = &.{
        .{ "& .ask-submit:disabled", .{ .opacity = .number(0.6), .cursor = .progress } },
    },
};

pub const textarea: zx.Style = .{
    .display = .block,
    .width = .percent(100),
    .margin_top = .rem(0.25),
    .padding = .rem2(0.5, 1),
    .border_radius = .rem(0.375),
    .border = .raw("1px solid var(--color-border)"),
    .background = .variable("background"),
    .color = .variable("color-text"),
    .font = .inherit,
    .line_height = .number(1.5),
    .resize = .vertical,
    .disabled = &.{ .opacity = .number(0.6), .cursor = .progress },
    .focus = &.{ .outline = .raw("2px solid #3b82f6"), .outline_offset = .px(1) },
};

// Ask
pub const content: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(1.5),
};

pub const form_wrap: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(1),
};

pub const title: zx.Style = .{
    .font_size = .rem(1.5),
    .font_weight = .number(600),
    .color = .variable("color-text"),
    .margin = .px(0),
};

pub const intro: zx.Style = .{
    .margin = .px(0),
    .color = .variable("color-text-secondary"),
    .line_height = .number(1.6),
};

pub const flash: zx.Style = .{
    .margin = .px(0),
    .padding = .rem2(0.75, 1),
    .border_radius = .rem(0.5),
    .font_size = .rem(0.875),
};

pub const flash_success: zx.Style = .{
    .background = .raw("color-mix(in srgb, #22c55e 12%, transparent)"),
    .color = .hex(0x166534),
    .border = .raw("1px solid color-mix(in srgb, #22c55e 30%, transparent)"),
    .nest = &.{
        .{ dark, .{
            .color = .hex(0xbbf7d0),
            .background = .raw("color-mix(in srgb, #22c55e 18%, transparent)"),
        } },
    },
};

pub const form_card: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.75),
    .width = .percent(100),
    .border = .raw("1px solid color-mix(in srgb, #3b82f6 35%, var(--color-border))"),
    .border_radius = .rem(0.5),
    .padding = .rem(0.75),
};

pub const form_actions: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .justify_content = .flex_end,
    .gap = .rem(0.75),
};

// Always rendered (empty when idle) so a status never shifts the layout.
pub const status: zx.Style = .{
    .flex = .number(1),
    .min_width = .px(0),
    .margin = .px(0),
    .font_size = .rem(0.875),
    .line_height = .rem(1.25),
    .color = .variable("color-text-secondary"),
};

pub const status_ok: zx.Style = .{
    .color = .hex(0x15803d),
    .nest = &.{
        .{ dark, .{ .color = .hex(0x86efac) } },
    },
};

pub const status_err: zx.Style = .{
    .color = .hex(0xb91c1c),
    .nest = &.{
        .{ dark, .{ .color = .hex(0xfca5a5) } },
    },
};

pub const list: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(0.5),
    .margin_top = .rem(0.5),
};

pub const list_title: zx.Style = .{
    .margin = .raw("0 0 0.25rem"),
    .font_size = .rem(1),
    .font_weight = .number(600),
    .color = .variable("color-text-secondary"),
};

pub const item: zx.Style = .{
    .width = .percent(100),
    .border = .raw("1px solid var(--color-border)"),
    .border_radius = .rem(0.5),
    .padding = .rem(0.75),
};

pub const item_new: zx.Style = .{
    .border_color = .hex(0xfacc15),
    .background = .raw("color-mix(in srgb, #facc15 10%, transparent)"),
};

pub const badge: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .margin_bottom = .rem(0.5),
    .padding = .rem2(0.25, 0.5),
    .border_radius = .px(9999),
    .font_size = .rem(0.75),
    .font_weight = .number(500),
};

pub const badge_seen: zx.Style = .{
    .background = .hex(0xdcfce7),
    .color = .hex(0x166534),
    .nest = &.{
        .{ dark, .{
            .background = .raw("color-mix(in srgb, #22c55e 25%, transparent)"),
            .color = .hex(0xbbf7d0),
        } },
    },
};

pub const badge_unseen: zx.Style = .{
    .background = .hex(0xfef9c3),
    .color = .hex(0x854d0e),
    .nest = &.{
        .{ dark, .{
            .background = .raw("color-mix(in srgb, #eab308 25%, transparent)"),
            .color = .hex(0xfef08a),
        } },
    },
};

pub const item_question: zx.Style = .{
    .margin = .px(0),
    .font_size = .rem(0.875),
    .color = .variable("color-text"),
};

pub const item_meta: zx.Style = .{
    .margin = .raw("0.25rem 0 0"),
    .font_size = .rem(0.75),
    .color = .variable("color-text-muted"),
};

pub const item_answer: zx.Style = .{
    .margin_top = .rem(0.5),
    .padding = .rem(0.5),
    .border_radius = .rem(0.375),
    .background = .variable("color-nav"),
};

pub const item_answer_label: zx.Style = .{
    .margin = .raw("0 0 0.25rem"),
    .font_size = .rem(0.75),
    .color = .variable("color-text-muted"),
};

pub const item_answer_text: zx.Style = .{
    .margin = .px(0),
    .font_size = .rem(0.875),
    .color = .variable("color-text-secondary"),
};
