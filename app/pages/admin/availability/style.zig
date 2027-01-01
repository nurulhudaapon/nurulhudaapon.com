const zx = @import("zx");

pub const days: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .gap = .rem(0.375),
};

pub const day: zx.Style = .{
    .position = .relative,
    .nest = &.{
        .{ "& input", .{
            .position = .absolute,
            .opacity = .number(0),
            .inset = .px(0),
            .cursor = .pointer,
        } },
        .{ "& span", .{
            .display = .inline_flex,
            .align_items = .center,
            .justify_content = .center,
            .width = .px(52),
            .height = .px(34),
            .border = .raw("1px solid var(--adm-border-strong)"),
            .border_radius = .px(6),
            .font_weight = .number(500),
            .color = .variable("adm-muted"),
        } },
        .{ "& input:checked + span", .{
            .background = .variable("adm-text"),
            .border_color = .variable("adm-text"),
            .color = .variable("adm-surface"),
        } },
        .{ "& input:focus-visible + span", .{ .outline = .raw("2px solid var(--adm-accent)"), .outline_offset = .px(2) } },
    },
};

pub const slot_preview: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .gap = .rem(0.375),
    .margin_top = .rem(0.5),
    .nest = &.{
        .{ "& span", .{
            .padding = .rem2(0.125, 0.5),
            .border_radius = .px(4),
            .background = .variable("adm-active"),
            .font_family = .variable("font-mono"),
            .font_size = .px(12),
        } },
    },
};
