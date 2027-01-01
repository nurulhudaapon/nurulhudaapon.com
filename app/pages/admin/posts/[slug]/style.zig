const zx = @import("zx");

const max_900 = "@media (max-width: 900px)";
const min_901 = "@media (min-width: 901px)";

pub const menu: zx.Style = .{
    .nest = &.{
        .{ min_901, .{ .extra = "display: none !important; " } },
    },
};

pub const root: zx.Style = .{
    .flex = .number(1),
    .min_height = .px(0),
    .display = .flex,
    .flex_direction = .column,
    .background = .variable("adm-surface"),
    .nest = &.{
        // The sheet is the frame.
        .{ "& .kit-editor", .{
            .border = .px(0),
            .box_shadow = .none,
            .outline = .none,
            .background = .none,
        } },
        .{ "& .kit-editor-text, & .kit-editor > .kit-textarea", .{ .min_height = .vh(60), .padding = .px(0) } },
        .{ "& .kit-editor-text", .{ .font_size = .px(17) } },
    },
};

pub const bar: zx.Style = .{
    .flex = .none,
    .display = .flex,
    .align_items = .center,
    .justify_content = .space_between,
    .gap = .rem(1),
    .height = .px(64),
    .padding = .rem2(0, 1),
    .border_bottom = .raw("1px solid var(--adm-border)"),
};

pub const crumbs: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.5),
    .min_width = .px(0),
    .color = .variable("adm-muted"),
    .nest = &.{
        .{ "& a:not(.kit-btn)", .{ .font_weight = .number(500) } },
        .{ max_900, .{
            .nest = &.{
                .{ "& > span", .{ .display = .none } },
            },
        } },
    },
};

pub const bar_actions: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.5),
    .min_width = .px(0),
    .nest = &.{
        .{ max_900, .{
            .nest = &.{
                .{ "& .kit-badge", .{ .display = .none } },
            },
        } },
    },
};

pub const tools_lead: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(0.5),
    .min_width = .px(0),
};

pub const meta: zx.Style = .{
    .color = .variable("adm-muted"),
    .font_size = .px(13),
    .white_space = .nowrap,
    .font_variant_numeric = .tabular_nums,
    .nest = &.{
        .{ max_900, .{ .display = .none } },
    },
};

pub const doc: zx.Style = .{
    .flex = .number(1),
    .min_height = .px(0),
    .overflow_y = .auto,
    .overscroll_behavior = .contain,
    .scrollbar_gutter = .stable,
};

pub const sheet: zx.Style = .{
    .max_width = .rem(46),
    .margin = .raw("0 auto"),
    .padding = .raw("2rem 1.5rem 6rem"),
    .nest = &.{
        .{ max_900, .{ .padding = .raw("1.25rem 1rem 4rem") } },
    },
};

pub const tools: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .justify_content = .space_between,
    .gap = .rem(1),
    .margin_bottom = .rem(1.5),
};

pub const cover: zx.Style = .{
    .position = .relative,
    .margin = .raw("0 0 1.5rem"),
    .nest = &.{
        .{ "& img", .{
            .display = .block,
            .width = .percent(100),
            .aspect_ratio = .raw("16 / 9"),
            .object_fit = .cover,
            .border = .raw("1px solid var(--adm-border)"),
            .border_radius = .variable("adm-radius"),
        } },
    },
};

pub const cover_remove: zx.Style = .{
    .position = .absolute,
    .top = .rem(0.75),
    .right = .rem(0.75),
};

pub const title: zx.Style = .{
    .display = .block,
    .width = .percent(100),
    .padding = .px(0),
    .border = .px(0),
    .border_radius = .px(0),
    .background = .none,
    .box_shadow = .none,
    .color = .variable("adm-text"),
    .font_family = .inherit,
    .resize = .none,
    .outline = .none,
    .appearance = .none,
    .overflow = .hidden,
    .font_size = .rem(2.25),
    .font_weight = .number(700),
    .line_height = .number(1.2),
    .letter_spacing = .em(-0.02),
    .field_sizing = .content,
    .placeholder = &.{ .color = .variable("adm-border-strong") },
    .nest = &.{
        .{ max_900, .{ .font_size = .rem(1.75) } },
    },
};

pub const subtitle: zx.Style = .{
    .display = .block,
    .width = .percent(100),
    .padding = .px(0),
    .border = .px(0),
    .border_radius = .px(0),
    .background = .none,
    .box_shadow = .none,
    .font_family = .inherit,
    .resize = .none,
    .outline = .none,
    .appearance = .none,
    .margin_top = .rem(0.5),
    .font_size = .rem(1.25),
    .color = .variable("adm-muted"),
    .placeholder = &.{ .color = .variable("adm-border-strong") },
};

pub const body: zx.Style = .{
    .position = .relative,
    .margin_top = .rem(2),
};

pub const hidden: zx.Style = .{
    .extra = "display: none !important; ",
};

pub const preview: zx.Style = .{
    .max_width = .none,
};

pub const crumb_current: zx.Style = .{
    .nest = &.{
        .{ max_900, .{ .display = .none } },
    },
};
