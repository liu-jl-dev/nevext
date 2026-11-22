// 跨实现通用语料（60 条，A01 ~ H04），从 Go 侧逐条转写：
// ID / 输入 / pause / 期望产物 / 期望错误序列完全相同，只有源码转义写法不同
// （Zig 用 \u{XXXX} 写 UTF-8，Go 用 \uXXXX / \UXXXXXXXX）。
const std = @import("std");
const nt = @import("nevext");
const tf = @import("test_framework.zig");

pub const StmtSpec = struct { line: usize, strings: []const []const u8 };
pub const ErrSpec = struct { line: usize, kind: ErrorKind };
pub const ErrorKind = enum { UnclosedString, InvalidEscape, UnexpectedToken };
pub const CaseSpec = struct {
    id: []const u8,
    src: []const u8,
    ok: bool,
    pause: bool,
    prog: []const StmtSpec,
    errs: []const ErrSpec,
};

pub const cases = [_]CaseSpec{
    .{ .id = "A01", .src = "", .ok = true, .pause = true, .prog = &.{}, .errs = &.{} },
    .{ .id = "A02", .src = "abc", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"abc"} }}, .errs = &.{} },
    .{ .id = "A03", .src = "a, b\tc", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "a", "b", "c" } }}, .errs = &.{} },
    .{ .id = "A04", .src = "a b; c d; e", .ok = true, .pause = true, .prog = &.{ .{ .line = 1, .strings = &.{ "a", "b" } }, .{ .line = 1, .strings = &.{ "c", "d" } }, .{ .line = 1, .strings = &.{"e"} } }, .errs = &.{} },
    .{ .id = "A05", .src = "a; b", .ok = true, .pause = true, .prog = &.{ .{ .line = 1, .strings = &.{"a"} }, .{ .line = 1, .strings = &.{"b"} } }, .errs = &.{} },
    .{ .id = "A06", .src = ";;;a;", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{} },
    .{ .id = "A07", .src = "a,,b", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "a", "b" } }}, .errs = &.{} },
    .{ .id = "A08", .src = "  \t\n ", .ok = true, .pause = true, .prog = &.{}, .errs = &.{} },
    .{ .id = "A09", .src = "a b\nc d;", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "a", "b", "c", "d" } }}, .errs = &.{} },
    .{ .id = "A10", .src = "windowSize 1280, 720;", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "windowSize", "1280", "720" } }}, .errs = &.{} },
    .{ .id = "B01", .src = "\"hello world\" x", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "hello world", "x" } }}, .errs = &.{} },
    .{ .id = "B02", .src = "'abc'", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"abc"} }}, .errs = &.{} },
    .{ .id = "B03", .src = "\"\" z", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "", "z" } }}, .errs = &.{} },
    .{ .id = "B04", .src = "'a' \"b\" c", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "a", "b", "c" } }}, .errs = &.{} },
    .{ .id = "B05", .src = "'\"' \"'\"", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "\"", "'" } }}, .errs = &.{} },
    .{ .id = "B06", .src = "\"a\"b", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "a", "b" } }}, .errs = &.{} },
    .{ .id = "C01", .src = "\"a\\nb\"", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a\nb"} }}, .errs = &.{} },
    .{ .id = "C02", .src = "\"\\n\\r\\t\\v\\b\\f\"", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"\n\r\t\x0b\x08\x0c"} }}, .errs = &.{} },
    .{ .id = "C03", .src = "\"a\\\\\"", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a\\"} }}, .errs = &.{} },
    .{ .id = "C04", .src = "\"ab\\\"cd\"", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"ab\"cd"} }}, .errs = &.{} },
    .{ .id = "C05", .src = "'a\\qb'", .ok = false, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{.{ .line = 1, .kind = .InvalidEscape }} },
    .{ .id = "C06", .src = "\"a\\qb\"; c", .ok = false, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{.{ .line = 1, .kind = .InvalidEscape }} },
    .{ .id = "C07", .src = "\"a\\qb\"; c", .ok = false, .pause = false, .prog = &.{ .{ .line = 1, .strings = &.{"a"} }, .{ .line = 1, .strings = &.{"c"} } }, .errs = &.{.{ .line = 1, .kind = .InvalidEscape }} },
    .{ .id = "C08", .src = "\"a\\\nb\"", .ok = false, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{.{ .line = 1, .kind = .InvalidEscape }} },
    .{ .id = "C09", .src = "\"x\\ny\\tz\"", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"x\ny\tz"} }}, .errs = &.{} },
    .{ .id = "C10", .src = "\"a\\/b\"", .ok = false, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{.{ .line = 1, .kind = .InvalidEscape }} },
    .{ .id = "C11", .src = "\"\\u4e2d\\u6587\"", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"\u{4e2d}\u{6587}"} }}, .errs = &.{} },
    .{ .id = "C12", .src = "\"\\u4E2D\"", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"\u{4e2d}"} }}, .errs = &.{} },
    .{ .id = "C13", .src = "\"a\\ub\"", .ok = false, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{.{ .line = 1, .kind = .InvalidEscape }} },
    .{ .id = "C14", .src = "'a\\'b'", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a'b"} }}, .errs = &.{} },
    .{ .id = "D01", .src = "a\\b", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a\\b"} }}, .errs = &.{} },
    .{ .id = "D02", .src = "a\\nb", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a\\nb"} }}, .errs = &.{} },
    .{ .id = "D03", .src = "a\\qb", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a\\qb"} }}, .errs = &.{} },
    .{ .id = "D04", .src = "a\"b", .ok = false, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{ .{ .line = 1, .kind = .UnclosedString }, .{ .line = 1, .kind = .UnexpectedToken } } },
    .{ .id = "D05", .src = "a\"b", .ok = false, .pause = false, .prog = &.{ .{ .line = 1, .strings = &.{"a"} }, .{ .line = 1, .strings = &.{"b"} } }, .errs = &.{ .{ .line = 1, .kind = .UnclosedString }, .{ .line = 1, .kind = .UnexpectedToken } } },
    .{ .id = "D06", .src = "a'b", .ok = false, .pause = false, .prog = &.{ .{ .line = 1, .strings = &.{"a"} }, .{ .line = 1, .strings = &.{"b"} } }, .errs = &.{ .{ .line = 1, .kind = .UnclosedString }, .{ .line = 1, .kind = .UnexpectedToken } } },
    .{ .id = "D07", .src = "a//comment", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{} },
    .{ .id = "D08", .src = "a/**/ b", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "a", "b" } }}, .errs = &.{} },
    .{ .id = "D09", .src = "\"a//b\"", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a//b"} }}, .errs = &.{} },
    .{ .id = "D10", .src = "a\x08b", .ok = true, .pause = false, .prog = &.{.{ .line = 1, .strings = &.{"a\x08b"} }}, .errs = &.{} },
    .{ .id = "E01", .src = "// only comment", .ok = true, .pause = true, .prog = &.{}, .errs = &.{} },
    .{ .id = "E02", .src = "/* c1\nc2 */ d", .ok = true, .pause = true, .prog = &.{.{ .line = 2, .strings = &.{"d"} }}, .errs = &.{} },
    .{ .id = "E03", .src = "a /* xx", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{} },
    .{ .id = "E04", .src = "a /* x\nb; c;", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{} },
    .{ .id = "E05", .src = "/**/a", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{} },
    .{ .id = "E06", .src = "a //c1\n/* c2 */ b", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "a", "b" } }}, .errs = &.{} },
    .{ .id = "F01", .src = "a;\nb;\nc;", .ok = true, .pause = true, .prog = &.{ .{ .line = 1, .strings = &.{"a"} }, .{ .line = 2, .strings = &.{"b"} }, .{ .line = 3, .strings = &.{"c"} } }, .errs = &.{} },
    .{ .id = "F02", .src = "a;\r\nb;", .ok = true, .pause = true, .prog = &.{ .{ .line = 1, .strings = &.{"a"} }, .{ .line = 2, .strings = &.{"b"} } }, .errs = &.{} },
    .{ .id = "F03", .src = "\"a\nb\"; c;", .ok = true, .pause = true, .prog = &.{ .{ .line = 1, .strings = &.{"a\nb"} }, .{ .line = 2, .strings = &.{"c"} } }, .errs = &.{} },
    .{ .id = "F04", .src = "\"a\\\nb\"; c;", .ok = false, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{.{ .line = 1, .kind = .InvalidEscape }} },
    .{ .id = "F05", .src = "a \"b\nc", .ok = false, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{ .{ .line = 2, .kind = .UnclosedString }, .{ .line = 1, .kind = .UnexpectedToken } } },
    .{ .id = "G01", .src = "a \"bc", .ok = false, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{"a"} }}, .errs = &.{ .{ .line = 1, .kind = .UnclosedString }, .{ .line = 1, .kind = .UnexpectedToken } } },
    .{ .id = "G02", .src = "a \"bc", .ok = false, .pause = false, .prog = &.{ .{ .line = 1, .strings = &.{"a"} }, .{ .line = 1, .strings = &.{"bc"} } }, .errs = &.{ .{ .line = 1, .kind = .UnclosedString }, .{ .line = 1, .kind = .UnexpectedToken } } },
    .{ .id = "G03", .src = "\"a\\qb\" \"c\\qd\"; e", .ok = false, .pause = false, .prog = &.{ .{ .line = 1, .strings = &.{ "a", "c" } }, .{ .line = 1, .strings = &.{"e"} } }, .errs = &.{ .{ .line = 1, .kind = .InvalidEscape }, .{ .line = 1, .kind = .InvalidEscape } } },
    .{ .id = "G04", .src = "\"abc", .ok = false, .pause = true, .prog = &.{}, .errs = &.{ .{ .line = 1, .kind = .UnclosedString }, .{ .line = 1, .kind = .UnexpectedToken } } },
    .{ .id = "G05", .src = "\"a\nb", .ok = false, .pause = true, .prog = &.{}, .errs = &.{ .{ .line = 2, .kind = .UnclosedString }, .{ .line = 1, .kind = .UnexpectedToken } } },
    .{ .id = "H01", .src = "a;\"b\";c", .ok = true, .pause = true, .prog = &.{ .{ .line = 1, .strings = &.{"a"} }, .{ .line = 1, .strings = &.{"b"} }, .{ .line = 1, .strings = &.{"c"} } }, .errs = &.{} },
    .{ .id = "H02", .src = "\"\u{1F600}\" x", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "\u{1F600}", "x" } }}, .errs = &.{} },
    .{ .id = "H03", .src = "\"", .ok = false, .pause = true, .prog = &.{}, .errs = &.{ .{ .line = 1, .kind = .UnclosedString }, .{ .line = 1, .kind = .UnexpectedToken } } },
    .{ .id = "H04", .src = "\u{6d77}\u{4e0a}\u{751f}\u{660e}\u{6708} \u{5929}\u{6daf}\u{5171}\u{6b64}\u{65f6}", .ok = true, .pause = true, .prog = &.{.{ .line = 1, .strings = &.{ "\u{6d77}\u{4e0a}\u{751f}\u{660e}\u{6708}", "\u{5929}\u{6daf}\u{5171}\u{6b64}\u{65f6}" } }}, .errs = &.{} },
};

fn kindOf(msg: []const u8) ErrorKind {
    if (std.mem.indexOf(u8, msg, nt.UNCLOSED_MESSAGE) != null) return .UnclosedString;
    if (std.mem.indexOf(u8, msg, nt.INVALID_ESCAPE_MESSAGE) != null) return .InvalidEscape;
    return .UnexpectedToken;
}

fn lineOf(msg: []const u8) usize {
    const p = std.mem.indexOf(u8, msg, "line ") orelse return 0;
    var n: usize = 0;
    for (msg[p + 5 ..]) |c| {
        if (c < '0' or c > '9') break;
        n = n * 10 + (c - '0');
    }
    return n;
}

pub const RunOut = struct {
    result: nt.Status,
    prog: []const nt.Statement,
    lex_errs: []const []const u8,
    par_errs: []const []const u8,
};

pub fn run(allocator: std.mem.Allocator, src: []const u8, pause: bool) !RunOut {
    var lexer = nt.Lexer.init(allocator, src);
    defer lexer.deinit();
    var parser = nt.Parser.init(allocator);
    defer parser.deinit();
    const res = try parser.parseProgram(&lexer, pause);
    // toOwnedSlice 把缓冲区所有权转给调用方的 arena；否则 deinit 后返回的是悬垂切片
    const lex_errs = try lexer.errors.toOwnedSlice(allocator);
    const par_errs = try parser.errors.toOwnedSlice(allocator);
    return .{ .result = res.err, .prog = res.val, .lex_errs = lex_errs, .par_errs = par_errs };
}

fn semErrors(allocator: std.mem.Allocator, out: RunOut) ![]const []const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    for (out.lex_errs) |e| {
        try list.append(allocator, try std.fmt.allocPrint(allocator, "{d}:{s}", .{ lineOf(e), @tagName(kindOf(e)) }));
    }
    for (out.par_errs) |e| {
        try list.append(allocator, try std.fmt.allocPrint(allocator, "{d}:{s}", .{ lineOf(e), @tagName(kindOf(e)) }));
    }
    return list.toOwnedSlice(allocator);
}

fn checkCase(ctx: *tf.Context, id: []const u8) !void {
    var found: ?CaseSpec = null;
    for (cases) |c| if (std.mem.eql(u8, c.id, id)) {
        found = c;
        break;
    };
    const want = found orelse return error.CaseNotFound;
    const out = try run(ctx.allocator, want.src, want.pause);
    ctx.checkTrue(want.ok == (out.result == .Success), "返回值");
    ctx.checkInt(want.prog.len, out.prog.len, "语句数");
    for (out.prog, 0..) |stmt, i| {
        if (i >= want.prog.len) break;
        ctx.checkInt(want.prog[i].line, stmt.line, "语句行号");
        ctx.checkInt(want.prog[i].strings.len, stmt.strings.len, "串数");
        for (stmt.strings, 0..) |s, j| {
            if (j >= want.prog[i].strings.len) break;
            ctx.checkStr(want.prog[i].strings[j], s, "字符串内容");
        }
    }
    const got = try semErrors(ctx.allocator, out);
    ctx.checkInt(want.errs.len, got.len, "错误数");
    for (got, 0..) |e, i| {
        if (i >= want.errs.len) break;
        const exp = try std.fmt.allocPrint(ctx.allocator, "{d}:{s}", .{ want.errs[i].line, @tagName(want.errs[i].kind) });
        ctx.checkStr(exp, e, "错误");
    }
}

/// 统一入口：从 ctx.name（"Conformance.A01"）取出 ID 后查表。
/// Zig 的嵌套函数不能捕获局部变量，故不在循环里生成闭包。
pub fn checkCaseByName(ctx: *tf.Context) !void {
    const id = if (std.mem.startsWith(u8, ctx.name, "Conformance.")) ctx.name[12..] else ctx.name;
    try checkCase(ctx, id);
}

pub fn dump(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    for (cases) |c| {
        const out = try run(allocator, c.src, c.pause);
        var line_writer: std.Io.Writer.Allocating = .init(allocator);
        defer line_writer.deinit();
        const wr = &line_writer.writer;
        try wr.print("{s}|{s}|", .{ c.id, if (out.result == .Success) "OK" else "Err" });
        for (out.prog, 0..) |stmt, si| {
            if (si != 0) try wr.writeByte('|');
            try wr.print("{d}:[", .{stmt.line});
            for (stmt.strings, 0..) |s, j| {
                if (j != 0) try wr.writeByte(',');
                const shown = try tf.show(allocator, s);
                defer allocator.free(shown);
                try wr.writeByte('"');
                for (shown) |ch| {
                    if (ch == '"') try wr.writeAll("\\\"") else try wr.writeByte(ch);
                }
                try wr.writeByte('"');
            }
            try wr.writeByte(']');
        }
        try wr.writeByte('|');
        const errs = try semErrors(allocator, out);
        for (errs, 0..) |e, i| {
            if (i != 0) try wr.writeByte(',');
            try wr.writeAll(e);
        }
        try wr.print("|pause={s}\n", .{if (c.pause) "1" else "0"});
        try w.writeAll(line_writer.written());
    }
}

pub fn registerAll(reg: *tf.Registry) !void {
    for (cases) |c| {
        const name = try std.fmt.allocPrint(reg.allocator, "Conformance.{s}", .{c.id});
        try reg.register(name, checkCaseByName);
    }
}
