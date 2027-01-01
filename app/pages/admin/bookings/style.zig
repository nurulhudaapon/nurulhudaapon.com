const zx = @import("zx");

pub const url_row: zx.Style = .{
    .display = .flex,
    .gap = .rem(0.5),
};

pub const when: zx.Style = .{
    .flex_shrink = .number(0),
    .width = .px(64),
    .padding = .rem2(0.375, 0),
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .variable("adm-radius"),
    .text_align = .center,
    .background = .variable("adm-bg"),
    .line_height = .number(1.2),
};

pub const when_month: zx.Style = .{
    .display = .block,
    .font_size = .px(11),
    .text_transform = .uppercase,
    .letter_spacing = .em(0.04),
    .color = .variable("adm-accent"),
    .font_weight = .number(600),
};

pub const when_day: zx.Style = .{
    .display = .block,
    .font_size = .rem(1.375),
    .font_weight = .number(600),
};

pub const when_weekday: zx.Style = .{
    .display = .block,
    .font_size = .px(11),
    .color = .variable("adm-muted"),
};

pub const notes: zx.Style = .{
    .margin_top = .rem(0.5),
    .color = .variable("adm-muted"),
    .white_space = .pre_wrap,
    .overflow_wrap = .anywhere,
};
