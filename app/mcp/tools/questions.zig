const tool = @import("../tool.zig");
const ask = @import("../../ask.zig");

const Context = tool.Context;
const Result = tool.Result;

pub const tools = [_]tool.Def{
    tool.def("list_questions", .read, "Questions from /ask. filter: unanswered|answered|all (default unanswered).", list),
    tool.def("answer_question", .write, "Answer (or re-answer) a question; the asker sees it on /ask.", answer),
    tool.def("delete_question", .destructive, "Delete a question.", delete),
};

fn list(c: *Context, args: struct { filter: ask.Filter = .unanswered }) Result {
    return tool.ok(c, .{
        .filter = @tagName(args.filter),
        .counts = ask.counts(c.arena),
        .questions = try ask.list(c.arena, args.filter),
    });
}

fn answer(c: *Context, args: struct { id: i64, answer: []const u8 }) Result {
    ask.setAnswer(args.id, args.answer) catch |err| return switch (err) {
        error.EmptyAnswer => tool.fail(c, "Write an answer first."),
        else => err,
    };
    return tool.ok(c, .{ .id = args.id, .answered = true });
}

fn delete(c: *Context, args: struct { id: i64 }) Result {
    try ask.softDelete(args.id);
    return tool.ok(c, .{ .id = args.id, .deleted = true });
}
