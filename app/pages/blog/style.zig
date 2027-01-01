const zx = @import("zx");

// Blog list
pub const list: zx.Style = .{
    .display = .flex,
    .flex_direction = .column,
    .gap = .rem(2),
};

pub const item: zx.Style = .{
    .display = .block,
    .nest = &.{
        .{ "&:hover .blog-item-title", .{ .color = .variable("color-text-secondary") } },
    },
};

pub const item_title: zx.Style = .{
    .font_size = .rem(1.5),
    .font_weight = .number(600),
    .line_height = .number(1.3),
    .color = .variable("color-text"),
    .margin = .raw("0 0 0.5rem"),
    .transition = .raw("color 0.15s ease"),
};

pub const item_brief: zx.Style = .{
    .color = .variable("color-text-secondary"),
    .margin = .raw("0 0 1rem"),
    .display = .raw("-webkit-box"),
    .webkit_line_clamp = .number(2),
    .webkit_box_orient = .raw("vertical"),
    .overflow = .hidden,
};

pub const item_meta: zx.Style = .{
    .display = .flex,
    .align_items = .center,
    .gap = .rem(1),
    .font_size = .rem(0.875),
    .color = .variable("color-text-muted"),
};
