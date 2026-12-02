//! A WYSIWYG markdown editor for Ziex apps. `markdown` and `image` run anywhere;
//! `Editor` mounts on a contenteditable element in the browser. Style it with `editor.css`.
pub const markdown = @import("markdown.zig");
pub const image = @import("image.zig");
pub const Editor = @import("Editor.zig");
/// Base styles; theme with the `--ed-*` custom properties.
pub const css = @embedFile("editor.css");

test {
    _ = markdown;
    _ = image;
}
