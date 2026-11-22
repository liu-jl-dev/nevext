// test_main.zig —— Zig 测试入口
//
// 用法：
//   zig build test                  跑全部用例
//   zig build test -- Conformance.C0 按子串筛选
//   zig build test -- --dump        按 C++ 侧同一行格式打印 60 条语料结果
const std = @import("std");
const tf = @import("test_framework.zig");
const conf = @import("test_conformance.zig");
const impl = @import("test_impl.zig");

pub fn main(init: std.process.Init) !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var buf: [65536]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &buf);
    const w = &fw.interface;

    var args = std.process.Args.Iterator.initAllocator(init.minimal.args, allocator) catch unreachable;
    _ = args.next(); // argv[0]
    var filter: []const u8 = "";
    var dump = false;
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--dump")) {
            dump = true;
        } else if (arg.len != 0) {
            filter = arg;
        }
    }

    if (dump) {
        try conf.dump(allocator, w);
        try w.flush();
        return;
    }
    if (filter.len != 0 and std.mem.eql(u8, filter, "--self-check")) {
        try tf.selfCheck(allocator);
        try w.writeAll("框架自检通过\n");
        try w.flush();
        return;
    }

    var registry = tf.Registry.init(allocator);
    defer registry.deinit();
    try conf.registerAll(&registry);
    try impl.registerAll(&registry);
    const code = try registry.run(w, filter);
    try w.flush();
    if (code != 0) std.process.exit(code);
}
