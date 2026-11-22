// test_impl.zig —— Zig 实现私有用例：对象复用、终止性、长裸串、大输入、
// 任意字节保真（ZI1 相关），与 Rust 的 RS-01~RS-05 同构。
const std = @import("std");
const nt = @import("nevext");
const tf = @import("test_framework.zig");
const conf = @import("test_conformance.zig");

fn resetIsReusable(ctx: *tf.Context) !void {
    var lexer = nt.Lexer.init(ctx.allocator, "a b");
    defer lexer.deinit();
    var parser = nt.Parser.init(ctx.allocator);
    defer parser.deinit();

    const first = try parser.parseProgram(&lexer, true);
    ctx.checkInt(1, first.val.len, "第一次语句数");
    ctx.checkTrue(first.err == .Success, "第一次返回值");

    lexer.reset("c; d");
    parser.reset();
    const second = try parser.parseProgram(&lexer, true);
    ctx.checkInt(2, second.val.len, "第二次语句数");
    if (second.val.len >= 2) {
        ctx.checkStr("c", second.val[0].strings[0], "第 1 条语句");
        ctx.checkStr("d", second.val[1].strings[0], "第 2 条语句");
    }
    ctx.checkInt(0, parser.errors.items.len, "Parser 错误数（reset 应清空）");
}

fn pathologicalInputsTerminate(ctx: *tf.Context) !void {
    const inputs = [_][]const u8{
        "/*", "/**", "/* x", "\"", "'", "\\", "\"a\\", "a/", "a//", "a/*", ";", ";;;",
    };
    for (inputs) |src| {
        const out = try conf.run(ctx.allocator, src, false);
        ctx.checkTrue(out.result == .Success or out.result == .Error, "终止且返回");
    }
}

fn longRawTokenIsComplete(ctx: *tf.Context) !void {
    const long = try ctx.allocator.alloc(u8, 4096);
    @memset(long, 'x');
    var lexer = nt.Lexer.init(ctx.allocator, long);
    defer lexer.deinit();
    var parser = nt.Parser.init(ctx.allocator);
    defer parser.deinit();
    const res = try parser.parseProgram(&lexer, true);
    ctx.checkInt(1, res.val.len, "语句数");
    if (res.val.len == 1) {
        ctx.checkInt(4096, res.val[0].strings[0].len, "长裸串长度");
    }
}

fn manyStatementsAreAllParsed(ctx: *tf.Context) !void {
    var input: std.ArrayList(u8) = .empty;
    defer input.deinit(ctx.allocator);
    for (0..500) |_| try input.appendSlice(ctx.allocator, "abc; ");
    const out = try conf.run(ctx.allocator, input.items, true);
    ctx.checkInt(500, out.prog.len, "语句数");
}

fn arbitraryBytesPreserved(ctx: *tf.Context) !void {
    const src = "\"\x80\xff\"";
    const out = try conf.run(ctx.allocator, src, true);
    ctx.checkTrue(out.result == .Success, "非 UTF-8 字节仍可解析");
    if (out.prog.len == 1 and out.prog[0].strings.len == 1) {
        ctx.checkInt(2, out.prog[0].strings[0].len, "元素数按字节（ZI1）");
        ctx.checkStr("\x80\xff", out.prog[0].strings[0], "任意字节原样保留");
    } else {
        ctx.checkInt(1, out.prog.len, "语句数");
    }
}

fn injectEscapeIsHonored(ctx: *tf.Context) !void {
    var lexer = nt.Lexer.init(ctx.allocator, "\"a\\nb\"");
    defer lexer.deinit();
    var parser = nt.Parser.withEscape(ctx.allocator, nt.nullEscape);
    defer parser.deinit();
    const res = try parser.parseProgram(&lexer, true);
    ctx.checkTrue(res.err == .Success, "返回值");
    if (res.val.len == 1) {
        ctx.checkStr("a\\nb", res.val[0].strings[0], "nullEscape 不展开");
    }
}

pub fn registerAll(reg: *tf.Registry) !void {
    try reg.register("Impl.ResetIsReusable", resetIsReusable);
    try reg.register("Impl.PathologicalInputsTerminate", pathologicalInputsTerminate);
    try reg.register("Impl.LongRawTokenIsComplete", longRawTokenIsComplete);
    try reg.register("Impl.ManyStatementsAreAllParsed", manyStatementsAreAllParsed);
    try reg.register("Impl.ArbitraryBytesPreserved", arbitraryBytesPreserved);
    try reg.register("Impl.InjectEscapeIsHonored", injectEscapeIsHonored);
}
