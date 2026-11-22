// test_framework.zig —— 极简单元测试框架（零第三方依赖）
//
// 与 C++/Go 侧同一设计：不用 std.testing 做断言，自己计数式上报，
// 单个断言失败不中断用例；支持用例名子串筛选、--dump、失败即非零退出码。

const std = @import("std");

pub const Context = struct {
    allocator: std.mem.Allocator,
    w: *std.Io.Writer,
    name: []const u8,
    checks: usize = 0,
    failures: usize = 0,

    pub fn fail(self: *Context, label: []const u8, detail: []const u8) void {
        self.failures += 1;
        self.w.print("    [FAIL] {s}\n           {s}\n", .{ label, detail }) catch {};
    }

    pub fn checkTrue(self: *Context, cond: bool, label: []const u8) void {
        self.checks += 1;
        if (!cond) self.fail(label, "期望为真");
    }

    pub fn checkFalse(self: *Context, cond: bool, label: []const u8) void {
        self.checks += 1;
        if (cond) self.fail(label, "期望为假");
    }

    /// 字符串断言：失败时双方都走 quote（show + 引号），便于看控制字符。
    pub fn checkStr(self: *Context, expected: []const u8, actual: []const u8, label: []const u8) void {
        self.checks += 1;
        if (!std.mem.eql(u8, expected, actual)) {
            const e = quote(self.allocator, expected) catch return;
            defer self.allocator.free(e);
            const a = quote(self.allocator, actual) catch return;
            defer self.allocator.free(a);
            const detail = std.fmt.allocPrint(self.allocator, "期望 {s}，实际 {s}", .{ e, a }) catch return;
            defer self.allocator.free(detail);
            self.fail(label, detail);
        }
    }

    pub fn checkInt(self: *Context, expected: usize, actual: usize, label: []const u8) void {
        self.checks += 1;
        if (expected != actual) {
            const detail = std.fmt.allocPrint(self.allocator, "期望 {d}，实际 {d}", .{ expected, actual }) catch return;
            defer self.allocator.free(detail);
            self.fail(label, detail);
        }
    }
};

pub const CaseFn = *const fn (*Context) anyerror!void;

pub const Registry = struct {
    allocator: std.mem.Allocator,
    names: std.ArrayList([]const u8) = .empty,
    funcs: std.ArrayList(CaseFn) = .empty,

    pub fn init(allocator: std.mem.Allocator) Registry {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Registry) void {
        self.names.deinit(self.allocator);
        self.funcs.deinit(self.allocator);
    }

    pub fn register(self: *Registry, name: []const u8, f: CaseFn) !void {
        try self.names.append(self.allocator, name);
        try self.funcs.append(self.allocator, f);
    }

    pub fn run(self: *Registry, w: *std.Io.Writer, filter: []const u8) !u8 {
        try w.writeAll("==== nevext Zig 单元测试 ====\n");
        var passed: usize = 0;
        var failed: usize = 0;
        var total_checks: usize = 0;
        var total_failures: usize = 0;

        for (self.names.items, self.funcs.items) |name, f| {
            if (filter.len != 0 and std.mem.indexOf(u8, name, filter) == null) continue;
            try w.print("[ RUN  ] {s}\n", .{name});
            var ctx = Context{ .allocator = self.allocator, .w = w, .name = name };
            f(&ctx) catch |err| {
                ctx.failures += 1;
                try w.print("    [FAIL] 用例抛出异常: {s}\n", .{@errorName(err)});
            };
            total_checks += ctx.checks;
            total_failures += ctx.failures;
            if (ctx.failures != 0) {
                failed += 1;
                try w.print("[ FAIL ] {s}   失败断言 {d}/{d}\n", .{ name, ctx.failures, ctx.checks });
            } else {
                passed += 1;
                try w.print("[  OK  ] {s}   {d} 个断言通过\n", .{ name, ctx.checks });
            }
        }

        try w.print("--------------------------------------------------\n用例: {d}，通过: {d}，失败: {d}\n断言: {d}，失败: {d}\n", .{
            passed + failed,
            passed,
            failed,
            total_checks,
            total_failures,
        });
        if (failed != 0) {
            try w.writeAll("结果: 失败\n");
            return 1;
        }
        try w.writeAll("结果: 全部通过\n");
        return 0;
    }
};

/// show 把控制字符转成可见转义，与 C++/Go 侧 EscapeVisible 逐项一致：
/// 六个具名控制字符用 \n \r \t \v \b \f，反斜杠翻倍，其余控制字符 \xNN。
/// 按字节处理；>=0x80 的字节原样透传。
pub fn show(allocator: std.mem.Allocator, s: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    for (s) |c| {
        switch (c) {
            '\n' => try out.appendSlice(allocator, "\\n"),
            '\r' => try out.appendSlice(allocator, "\\r"),
            '\t' => try out.appendSlice(allocator, "\\t"),
            0x0b => try out.appendSlice(allocator, "\\v"),
            0x08 => try out.appendSlice(allocator, "\\b"),
            0x0c => try out.appendSlice(allocator, "\\f"),
            '\\' => try out.appendSlice(allocator, "\\\\"),
            else => if (c < 0x20 or c == 0x7f) {
                const hex = try std.fmt.allocPrint(allocator, "\\x{X:0>2}", .{c});
                defer allocator.free(hex);
                try out.appendSlice(allocator, hex);
            } else {
                try out.append(allocator, c);
            },
        }
    }
    return out.toOwnedSlice(allocator);
}

/// quote = show 结果两侧加引号。
pub fn quote(allocator: std.mem.Allocator, s: []const u8) ![]u8 {
    const shown = try show(allocator, s);
    defer allocator.free(shown);
    return std.fmt.allocPrint(allocator, "\"{s}\"", .{shown});
}

/// 框架自检：确保 show 与 C++ 侧一致（手工调起）。
pub fn selfCheck(allocator: std.mem.Allocator) !void {
    const cases = [_][2][]const u8{
        .{ "\n\r\t\x0b\x08\x0c", "\\n\\r\\t\\v\\b\\f" },
        .{ "\\", "\\\\" },
        .{ "\x01", "\\x01" },
        .{ "\x7f", "\\x7F" },
        .{ "中", "中" },
    };
    for (cases) |c| {
        const got = try show(allocator, c[0]);
        defer allocator.free(got);
        if (!std.mem.eql(u8, got, c[1])) return error.SelfCheckFailed;
    }
}
