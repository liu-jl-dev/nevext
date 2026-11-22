// demo01.zig —— Nevext 的 Zig 示例程序
//
// 无参数：解析内置示例；传文件路径：按 UTF-8 读入并解析。
// 输出格式与其余八份 demo01 逐字节一致（demo 门禁）。
// 退出码：0 解析成功；1 有词法/语法错误；2 文件打不开。
const std = @import("std");
const nevext = @import("nevext");

/// 内置示例：单行注释、裸串与引号串、多行注释、末句省略分号。
/// 与 C++ 版 kBuiltinInput 逐字节一致：首行是注释，故第 2 行才是第一条语句。
const BUILTIN =
    "  // 单行注释\n" ++
    "  hello \"world\";\n" ++
    "  /*            \n" ++
    "  多行注释      \n" ++
    "  */            \n" ++
    "海上生明月 天涯共此时 // 最后一个语句可以没有分号结尾";

pub fn main(init: std.process.Init) !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var args = std.process.Args.Iterator.initAllocator(init.minimal.args, allocator) catch unreachable;
    _ = args.next(); // argv[0]
    const arg1 = args.next();

    var input: []const u8 = BUILTIN;
    if (arg1) |path| {
        // 与其余实现一致：读失败只在 stderr 打 cannot open: <路径>，退出码 2
        const file = std.Io.Dir.cwd().openFile(init.io, path, .{}) catch {
            var errbuf: [1024]u8 = undefined;
            var ew = std.Io.File.stderr().writer(init.io, &errbuf);
            try ew.interface.print("cannot open: {s}\n", .{path});
            try ew.interface.flush();
            std.process.exit(2);
        };
        defer file.close(init.io);
        const size = file.stat(init.io) catch {
            var errbuf: [1024]u8 = undefined;
            var ew = std.Io.File.stderr().writer(init.io, &errbuf);
            try ew.interface.print("cannot open: {s}\n", .{path});
            try ew.interface.flush();
            std.process.exit(2);
        };
        var rbuf: [8192]u8 = undefined;
        var reader = file.reader(init.io, &rbuf);
        input = reader.interface.readAllocAll(allocator, @intCast(size.size)) catch {
            var errbuf: [1024]u8 = undefined;
            var ew = std.Io.File.stderr().writer(init.io, &errbuf);
            try ew.interface.print("cannot open: {s}\n", .{path});
            try ew.interface.flush();
            std.process.exit(2);
        };
        // Windows 文本模式读文件可能带 BOM，剥掉 UTF-8 BOM（与其余实现一致）
        if (input.len >= 3 and input[0] == 0xef and input[1] == 0xbb and input[2] == 0xbf) {
            input = input[3..];
        }
    }

    var lexer = nevext.Lexer.init(allocator, input);
    defer lexer.deinit();
    var parser = nevext.Parser.init(allocator);
    defer parser.deinit();
    const res = try parser.parseProgram(&lexer, true);

    var buf: [65536]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &buf);
    const w = &fw.interface;

    const has_errors = lexer.errors.items.len != 0 or parser.errors.items.len != 0 or res.err == .Error;
    if (has_errors) {
        // 有错：只打印两个错误容器，格式与其余实现逐字一致
        try w.writeAll("==== Lexer errors =============================\n");
        try w.writeAll("==== Parser errors =============================\n");
        for (parser.errors.items) |e| try w.print("{s}\n", .{e});
        try w.flush();
        std.process.exit(1);
    }

    // 无错：只打印语句（两个空格缩进，每个串后跟一个空格）
    try w.print("statements num: {d}\n", .{res.val.len});
    for (res.val, 0..) |stmt, i| {
        try w.print("statement {d} at line {d}:\n  ", .{ i + 1, stmt.line });
        for (stmt.strings) |str| try w.print("{s} ", .{str});
        try w.writeByte('\n');
    }
    try w.flush();
}
