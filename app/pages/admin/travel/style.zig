const zx = @import("zx");

const max_1100 = "@media (max-width: 1100px)";
const max_700 = "@media (max-width: 700px)";

pub const root: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("minmax(0, 1fr) 320px"),
    .gap = .px(16),
    .align_items = .start,
    .margin_bottom = .px(16),
    .nest = &.{
        .{ max_1100, .{ .grid_template_columns = .raw("minmax(0, 1fr)") } },
    },
};

pub const stage: zx.Style = .{
    .position = .relative,
    .display = .grid,
    .place_items = .center,
    .overflow = .hidden,
    .border_radius = .variable("adm-radius"),
    .background = .hex(0x02040a),
    .nest = &.{
        .{ "& canvas", .{ .display = .block, .width = .percent(100), .aspect_ratio = .raw("16 / 9") } },
        .{ "&.is-tall canvas, &.is-square canvas", .{
            .width = .auto,
            .max_width = .percent(100),
            .height = .raw("min(72dvh, 760px)"),
            .aspect_ratio = .raw("9 / 16"),
        } },
        .{ "&.is-square canvas", .{ .aspect_ratio = .number(1) } },
    },
};

pub const empty: zx.Style = .{
    .position = .absolute,
    .inset = .px(0),
    .display = .grid,
    .place_content = .center,
    .gap = .px(4),
    .padding = .px(24),
    .text_align = .center,
    .color = .raw("rgb(255 255 255 / 0.75)"),
    .nest = &.{
        .{ "& p", .{ .margin = .px(0) } },
    },
};

pub const empty_title: zx.Style = .{
    .color = .hex(0xffffff),
    .font_size = .px(18),
    .font_weight = .number(600),
};

pub const transport: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .px(12),
    .margin_top = .px(10),
    .nest = &.{
        .{ "& input", .{ .flex = .number(1), .min_width = .px(0) } },
    },
};

pub const time: zx.Style = .{
    .min_width = .px(84),
    .color = .variable("adm-muted"),
    .font_variant_numeric = .tabular_nums,
    .text_align = .right,
};

pub const panel: zx.Style = .{
    .display = .grid,
    .gap = .px(14),
    .padding = .px(16),
    .nest = &.{
        .{ "& > *", .{ .min_width = .px(0) } },
    },
};

pub const pair: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("1fr 1fr"),
    .gap = .px(10),
    .nest = &.{
        .{ "& > *", .{ .min_width = .px(0) } },
    },
};

pub const export_panel: zx.Style = .{
    .display = .grid,
    .gap = .px(8),
    .padding_top = .px(14),
    .border_top = .raw("1px solid var(--adm-border)"),
};

pub const fields: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("repeat(auto-fit, minmax(130px, 1fr))"),
    .gap = .px(10),
};

pub const find: zx.Style = .{
    .position = .relative,
};

pub const found: zx.Style = .{
    .position = .absolute,
    .z_index = .number(5),
    .inset = .raw("calc(100% + 4px) 0 auto"),
    .display = .grid,
    .padding = .px(4),
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .variable("adm-radius"),
    .background = .variable("adm-surface"),
    .box_shadow = .raw("0 8px 24px rgb(0 0 0 / 0.16)"),
    .nest = &.{
        .{ "& button", .{
            .padding = .px2(7, 10),
            .border = .px(0),
            .border_radius = .px(6),
            .background = .none,
            .color = .inherit,
            .font = .inherit,
            .text_align = .left,
            .cursor = .pointer,
        } },
        .{ "& button:hover, & button:focus-visible", .{ .background = .variable("adm-hover") } },
    },
};

pub const stop: zx.Style = .{
    .display = .grid,
    .grid_template_columns = .raw("auto minmax(0, 1fr) 190px 130px auto auto"),
    .align_items = .center,
    .gap = .px(12),
    .padding = .px2(10, 16),
    .border_bottom = .raw("1px solid var(--adm-border)"),
    .last_child = &.{ .border_bottom = .px(0) },
    .nest = &.{
        .{ "&.is-hidden .admin-travel-stop-name, &.is-hidden .admin-travel-stop-dates", .{ .opacity = .number(0.5) } },
        .{ max_700, .{
            .grid_template_columns = .raw("auto minmax(0, 1fr) auto"),
            .nest = &.{
                .{ "& select", .{ .grid_column = .number(2), .grid_row = .number(3) } },
            },
        } },
    },
};

pub const stop_tools: zx.Style = .{
    .display = .flex,
};

pub const undo: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .justify_content = .space_between,
    .gap = .px(12),
    .padding = .px2(10, 16),
};

pub const dialog: zx.Style = .{
    .width = .raw("min(44rem, calc(100vw - 2rem))"),
};

pub const map: zx.Style = .{
    .position = .relative,
    .overflow = .hidden,
    .border = .raw("1px solid var(--adm-border)"),
    .border_radius = .variable("adm-radius"),
    .nest = &.{
        .{ "& canvas", .{
            .display = .block,
            .width = .percent(100),
            .height = .raw("min(320px, 38dvh)"),
            .cursor = .crosshair,
            .touch_action = .none,
        } },
    },
};

pub const map_zoom: zx.Style = .{
    .position = .absolute,
    .top = .px(8),
    .right = .px(8),
    .display = .grid,
    .gap = .px(4),
    .nest = &.{
        .{ "& button", .{ .background = .variable("adm-surface") } },
    },
};

pub const photos: zx.Style = .{
    .display = .flex,
    .flex_wrap = .wrap,
    .gap = .px(8),
};

pub const photo: zx.Style = .{
    .position = .relative,
    .height = .px(76),
    .nest = &.{
        .{ "& img", .{
            .display = .block,
            .height = .percent(100),
            .min_width = .px(40),
            .border_radius = .px(6),
        } },
        .{ "& button", .{
            .position = .absolute,
            .top = .px(4),
            .right = .px(4),
            .width = .px(24),
            .height = .px(24),
            .min_height = .px(0),
            .padding = .px(0),
            .background = .variable("adm-surface"),
        } },
    },
};

pub const photo_add: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .px(6),
    .height = .px(76),
    .padding = .px2(0, 16),
    .border = .raw("1px dashed var(--adm-border)"),
    .border_radius = .px(6),
    .color = .variable("adm-muted"),
    .cursor = .pointer,
    .hover = &.{ .background = .variable("adm-hover") },
    .nest = &.{
        .{ "&.is-disabled", .{ .pointer_events = .none } },
    },
};

pub const count: zx.Style = .{
    .display = .inline_flex,
    .align_items = .center,
    .gap = .px(4),
};

pub const map_credit: zx.Style = .{
    .position = .absolute,
    .right = .px(0),
    .bottom = .px(0),
    .padding = .px2(1, 6),
    .background = .raw("rgb(255 255 255 / 0.8)"),
    .color = .hex(0x333333),
    .font_size = .px(11),
};

pub const stop_name: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .px(10),
    .nest = &.{
        .{ "& input", .{ .max_width = .px(260) } },
        .{ "& .kit-hint", .{ .white_space = .nowrap } },
        .{ max_700, .{
            .nest = &.{
                .{ "& .kit-hint", .{ .display = .none } },
            },
        } },
    },
};

pub const stop_dates: zx.Style = .{
    .color = .variable("adm-muted"),
    .font_variant_numeric = .tabular_nums,
    .nest = &.{
        .{ max_700, .{ .grid_column = .raw("2 / -1"), .grid_row = .number(2) } },
    },
};
