// nevext.zig —— Nevext 的 Zig 实现（单文件，零依赖，Zig 0.17+）
//
// 行为基准：cpp/nevext/nevext.hpp（C++ 参考实现）。所有错误消息文本、
// 错误恢复语义、行号规则与 C++ 逐字/逐条对齐。
//
// 字符串模型：[]const u8 字节序列。Zig 源码按 UTF-8 编码，字面量直接是
// UTF-8 字节；语法结构字符全在 ASCII 区间，UTF-8 多字节不含 ASCII 字节，
// 因此按字节扫描与 C++ 的 UTF-16 码元扫描行为等价（见 X2 / ZI1 / ZI2）。
//
// 内存：所有产物（Token.literal、Statement.strings、errors）都是输入串上的
// 切片或静态文本，不额外分配；调用方负责保证输入串活得比解析结果久。
// 动态容器由调用方传入 allocator（std.mem.Allocator）。

const std = @import("std");

/// 库版本。与 CHANGELOG.md / git tag 同步，由 tools/check_version.py 守护。
pub const VERSION = "0.4.0";

/// 三条错误消息，与 C++ 逐字一致（含句号后的空格）。
pub const UNCLOSED_MESSAGE = "unclosed string literal. ";
pub const INVALID_ESCAPE_MESSAGE = "invalid escape character. ";
pub const UNEXPECTED_MESSAGE = "unexpected token. ";

/// 词法单元类型。取值与 C++ 的 TokenType 枚举逐项对应（0 起）。
pub const TokenType = enum(u8) {
    Unexpected = 0,
    EndOfFile = 1,
    RawStr = 2,
    QuotedStr = 3,
    Sep = 4,
};

/// 解析结果码。Success 为 0（避开 std 的 Result 命名冲突，叫 Status）。
pub const Status = enum(u8) {
    Success = 0,
    Error = 1,
};

/// 词法单元。literal 是输入缓冲区上的字节切片，EOF / Unexpected 时为空。
pub const Token = struct {
    kind: TokenType = .Unexpected,
    line: usize = 0,
    literal: []const u8 = "",
};

/// 一条语句：起始行号 + 展开转义后的字符串列表。
pub const Statement = struct {
    line: usize,
    strings: []const []const u8,
};

/// 解析结果。err 取 Status；val 是语句列表。
pub const ParseResult = struct {
    err: Status = .Success,
    val: []const Statement = &.{},
};

/// 判断是否空白字符（与 C++ 的 whiteChars 逐项一致）。
fn isWhite(c: u8) bool {
    return switch (c) {
        ' ', ',', '\t', 0x0b, 0x0c, '\n', '\r' => true,
        else => false,
    };
}

/// 判断裸串终止字符（与 C++ 的 rawStrEndChars 逐项一致）。
fn isRawStrEnd(c: u8) bool {
    return c == ';' or c == '"' or c == '\'';
}

/// 转义函数签名：返回 (err, val, reason)。
/// reason 为 "unclosed" | "invalid" | ""；失败时 val 保留已展开前缀。
pub const EscapeFunc = *const fn (allocator: std.mem.Allocator, src: []const u8) EscapeOutcome;

/// 转义展开的产物（Zig 不能返回匿名元组作为公开签名，用具名结构）。
pub const EscapeOutcome = struct {
    err: Status,
    val: []const u8,
    reason: []const u8,
};

// ---------------------------------------------------------------------------
// 词法
// ---------------------------------------------------------------------------

/// 词法分析器。input 按字节扫描；errors 由调用方提供的 allocator 追加。
pub const Lexer = struct {
    allocator: std.mem.Allocator,
    code: []const u8,
    pos: usize = 0,
    line: usize = 1,
    errors: std.ArrayList([]const u8) = .empty,

    pub fn init(allocator: std.mem.Allocator, code: []const u8) Lexer {
        return .{ .allocator = allocator, .code = code };
    }

    /// 复用同一对象解析新输入：行号、游标与错误容器回到初始状态。
    pub fn reset(self: *Lexer, code: []const u8) void {
        self.code = code;
        self.pos = 0;
        self.line = 1;
        self.errors.clearRetainingCapacity();
    }

    pub fn deinit(self: *Lexer) void {
        self.errors.deinit(self.allocator);
    }

    /// 取下一 token。输入耗尽后重复调用会一直得到 EndOfFile。
    pub fn nextToken(self: *Lexer) Token {
        var token = Token{};
        self.skipWs();
        token.line = self.line;

        if (self.pos >= self.code.len) {
            token.kind = .EndOfFile;
        } else if (self.code[self.pos] == ';') {
            token.kind = .Sep;
            token.literal = self.code[self.pos .. self.pos + 1];
            self.pos += 1;
        } else if (self.code[self.pos] == '"' or self.code[self.pos] == '\'') {
            const quote = self.code[self.pos];
            const res = self.scanQuotedString(quote);
            if (res.err != .Success) {
                // 出错只吞掉开头引号，后续 token 仍可继续读出（与 C++ 一致）
                token.kind = .Unexpected;
            } else {
                token.kind = .QuotedStr;
                token.literal = res.val;
            }
        } else {
            const res = self.scanRawString();
            if (res.err != .Success) {
                // 一个字节都无法推进（撞上终止字符），吞掉 1 字节避免死循环
                token.kind = .Unexpected;
                self.pos += 1;
            } else {
                token.kind = .RawStr;
                token.literal = res.val;
            }
        }
        return token;
    }

    // --------------------------------------------------------------- 私有

    /// 引号串扫描：保留转义序列原文，跨行与被转义的换行都推进物理行号。
    fn scanQuotedString(self: *Lexer, quote: u8) EscapeOutcome {
        const quote_pos = self.pos;
        self.pos += 1; // 跳过开头的引号
        const start = self.pos;
        while (self.pos < self.code.len) {
            const c = self.code[self.pos];
            if (c == '\\') {
                self.pos += 1;
                if (self.pos >= self.code.len) {
                    self.pushError(UNCLOSED_MESSAGE);
                    self.pos = quote_pos + 1; // 出错只吞开头引号，与 C++/Rust 一致
                    return .{ .err = .Error, .val = "", .reason = "unclosed" };
                }
                // 被转义的字符若是换行，物理行号同样要推进
                if (self.code[self.pos] == '\n') self.line += 1;
                self.pos += 1;
            } else if (c == quote) {
                const val = self.code[start..self.pos];
                self.pos += 1; // 越过闭合引号
                return .{ .err = .Success, .val = val, .reason = "" };
            } else {
                if (c == '\n') self.line += 1; // 引号串可以跨行
                self.pos += 1;
            }
        }
        self.pushError(UNCLOSED_MESSAGE);
        self.pos = quote_pos + 1; // 出错只吞开头引号
        return .{ .err = .Error, .val = "", .reason = "unclosed" };
    }

    /// 裸串扫描：遇到空白、逗号、分号、引号或注释起始符即结束。
    fn scanRawString(self: *Lexer) EscapeOutcome {
        const start = self.pos;
        while (self.pos < self.code.len) {
            const c = self.code[self.pos];
            if (isWhite(c) or isRawStrEnd(c)) break;
            if (c == '/' and self.pos + 1 < self.code.len) {
                const nxt = self.code[self.pos + 1];
                if (nxt == '/' or nxt == '*') break;
            }
            self.pos += 1;
        }
        if (self.pos == start) {
            return .{ .err = .Error, .val = "", .reason = "invalid" };
        }
        return .{ .err = .Success, .val = self.code[start..self.pos], .reason = "" };
    }

    /// 跳过空白与两种注释。未闭合的块注释延伸到输入结束，不是错误。
    fn skipWs(self: *Lexer) void {
        while (self.pos < self.code.len) {
            const c = self.code[self.pos];
            if (isWhite(c)) {
                if (c == '\n') self.line += 1;
                self.pos += 1;
            } else if (self.starts("//")) {
                // 单行注释：跳到行尾（含换行符本身）
                if (std.mem.indexOfScalarPos(u8, self.code, self.pos, '\n')) |nl| {
                    self.pos = nl + 1;
                    self.line += 1;
                } else {
                    self.pos = self.code.len;
                }
            } else if (self.starts("/*")) {
                self.skipMultilineComment();
            } else {
                break;
            }
        }
    }

    fn skipMultilineComment(self: *Lexer) void {
        self.pos += 2; // 跳过 /*
        while (self.pos < self.code.len) {
            if (self.code[self.pos] == '*' and self.pos + 1 < self.code.len and self.code[self.pos + 1] == '/') {
                self.pos += 2;
                break;
            }
            if (self.code[self.pos] == '\n') self.line += 1;
            self.pos += 1;
        }
    }

    fn starts(self: *Lexer, form: []const u8) bool {
        return std.mem.startsWith(u8, self.code[self.pos..], form);
    }

    fn pushError(self: *Lexer, msg: []const u8) void {
        const line = std.fmt.allocPrint(self.allocator, "line {d}: {s}", .{ self.line, msg }) catch return;
        self.errors.append(self.allocator, line) catch return;
    }
};

// ---------------------------------------------------------------------------
// 转义展开
// ---------------------------------------------------------------------------

/// 不转义：原样返回（err 恒为 Success）。
pub fn nullEscape(allocator: std.mem.Allocator, src: []const u8) EscapeOutcome {
    _ = allocator;
    return .{ .err = .Success, .val = src, .reason = "" };
}

fn nevextEscapeChar(c: u8) ?[]const u8 {
    return switch (c) {
        '\\' => "\\",
        '\'' => "'",
        '"' => "\"",
        'n' => "\n",
        'r' => "\r",
        't' => "\t",
        'v' => "\x0b",
        'b' => "\x08",
        'f' => "\x0c",
        else => null,
    };
}

fn jsonEscapeChar(c: u8) ?[]const u8 {
    return switch (c) {
        '"' => "\"",
        '\\' => "\\",
        '/' => "/",
        'b' => "\x08",
        'f' => "\x0c",
        'n' => "\n",
        'r' => "\r",
        't' => "\t",
        else => null,
    };
}

/// Nevext 默认转义（v0.4.0 起）：classic 九项 + \uXXXX。
pub fn nevextEscape(allocator: std.mem.Allocator, src: []const u8) EscapeOutcome {
    return escapeWith(allocator, src, nevextEscapeChar, true);
}

/// 严格 JSON 转义（不含 \' 与 \v）。
pub fn jsonEscape(allocator: std.mem.Allocator, src: []const u8) EscapeOutcome {
    return escapeWith(allocator, src, jsonEscapeChar, true);
}

/// 展开骨架：失败时 val 保留已展开前缀。
fn escapeWith(
    allocator: std.mem.Allocator,
    src: []const u8,
    comptime escape_char: fn (u8) ?[]const u8,
    json_unicode: bool,
) EscapeOutcome {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    var i: usize = 0;
    while (i < src.len) {
        const rel = std.mem.indexOfScalarPos(u8, src, i, '\\') orelse {
            out.appendSlice(allocator, src[i..]) catch return failed(allocator, out.items, "invalid");
            break;
        };
        out.appendSlice(allocator, src[i..rel]) catch return failed(allocator, out.items, "invalid");
        if (rel + 1 >= src.len) {
            return failed(allocator, out.items, "unclosed");
        }
        const c = src[rel + 1];
        if (json_unicode and c == 'u') {
            if (rel + 6 > src.len) return failed(allocator, out.items, "invalid");
            var cp: u21 = 0;
            for (src[rel + 2 .. rel + 6]) |h| {
                const v: ?u8 = switch (h) {
                    '0'...'9' => h - '0',
                    'a'...'f' => h - 'a' + 10,
                    'A'...'F' => h - 'A' + 10,
                    else => null,
                };
                cp = cp * 16 + (v orelse return failed(allocator, out.items, "invalid"));
            }
            if (cp >= 0xD800 and cp <= 0xDFFF or cp > 0x10FFFF) {
                return failed(allocator, out.items, "invalid"); // 代理区 / 越界（ZI2）
            }
            var buf: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(cp, &buf) catch return failed(allocator, out.items, "invalid");
            out.appendSlice(allocator, buf[0..n]) catch return failed(allocator, out.items, "invalid");
            i = rel + 6;
            continue;
        }
        const mapped = escape_char(c) orelse return failed(allocator, out.items, "invalid");
        out.appendSlice(allocator, mapped) catch return failed(allocator, out.items, "invalid");
        i = rel + 2;
    }
    const val = allocator.dupe(u8, out.items) catch return failed(allocator, "", "invalid");
    return .{ .err = .Success, .val = val, .reason = "" };
}

fn failed(allocator: std.mem.Allocator, partial: []const u8, reason: []const u8) EscapeOutcome {
    const val = allocator.dupe(u8, partial) catch "";
    return .{ .err = .Error, .val = val, .reason = reason };
}

/// 历史入口，与 Parser 默认一致（nevextEscape 的同义词）。
pub fn expandEscapes(allocator: std.mem.Allocator, src: []const u8) EscapeOutcome {
    return nevextEscape(allocator, src);
}

// ---------------------------------------------------------------------------
// 语法
// ---------------------------------------------------------------------------

/// 语法分析器。不绑定词法器（同 Rust），每次调用显式传入。
pub const Parser = struct {
    allocator: std.mem.Allocator,
    errors: std.ArrayList([]const u8) = .empty,
    escape_func: EscapeFunc = nevextEscape,
    token: Token = .{},
    failed: bool = false,

    pub fn init(allocator: std.mem.Allocator) Parser {
        return .{ .allocator = allocator };
    }

    pub fn withEscape(allocator: std.mem.Allocator, f: EscapeFunc) Parser {
        var p = Parser.init(allocator);
        p.escape_func = f;
        return p;
    }

    pub fn deinit(self: *Parser) void {
        self.errors.deinit(self.allocator);
    }

    /// 清空上一轮的错误记录，复用同一对象。转义函数保持不变。
    pub fn reset(self: *Parser) void {
        self.errors.clearRetainingCapacity();
        self.token = .{};
        self.failed = false;
    }

    /// 解析整个程序。pause_when_error 为 true 时遇到第一个错误立即停止；
    /// 无论哪种模式，出错前已解析的语句都保留在返回值里。
    pub fn parseProgram(
        self: *Parser,
        lexer: *Lexer,
        pause_when_error: bool,
    ) !ParseResult {
        var val: std.ArrayList(Statement) = .empty;
        errdefer val.deinit(self.allocator);
        self.failed = false;

        while (true) {
            self.token = lexer.nextToken();
            switch (self.token.kind) {
                .EndOfFile => break, // 最后一个语句可以没有 ; 结尾
                .Sep => {}, // 空语句，不处理
                .RawStr, .QuotedStr => {
                    const stmt_line = self.token.line; // 先存：scanRest 会推进 token
                    var strings: std.ArrayList([]const u8) = .empty;
                    errdefer strings.deinit(self.allocator);
                    try strings.append(self.allocator, try self.toLiteral(self.token));
                    try self.scanRestOfStatement(lexer, &strings);
                    try val.append(self.allocator, .{
                        .line = stmt_line,
                        .strings = try strings.toOwnedSlice(self.allocator),
                    });
                },
                .Unexpected => {
                    // 词法错误以 Unexpected token 流到这里，必须标记 Error
                    try self.unexpectedTokenError();
                },
            }
            if (self.token.kind == .EndOfFile) break;
            if (pause_when_error and self.errors.items.len > 0) break;
        }

        return .{
            .err = if (self.failed) .Error else .Success,
            .val = try val.toOwnedSlice(self.allocator),
        };
    }

    fn scanRestOfStatement(
        self: *Parser,
        lexer: *Lexer,
        strings: *std.ArrayList([]const u8),
    ) !void {
        while (true) {
            self.token = lexer.nextToken();
            switch (self.token.kind) {
                .EndOfFile => return, // 最后一个语句可以没有 ; 结尾
                .Unexpected => {
                    try self.unexpectedTokenError();
                    return;
                },
                .RawStr, .QuotedStr => {
                    try strings.append(self.allocator, try self.toLiteral(self.token));
                },
                .Sep => return,
            }
        }
    }

    /// 只有 QuotedStr 才展开转义；失败保留部分结果并记录错误。
    fn toLiteral(self: *Parser, token: Token) ![]const u8 {
        if (token.kind != .QuotedStr) return token.literal;
        const res = self.escape_func(self.allocator, token.literal);
        if (res.err != .Success) {
            const msg = if (std.mem.eql(u8, res.reason, "unclosed")) UNCLOSED_MESSAGE else INVALID_ESCAPE_MESSAGE;
            const text = try std.fmt.allocPrint(self.allocator, "line {d}: {s}", .{ token.line, msg });
            try self.errors.append(self.allocator, text);
            self.failed = true;
        }
        return res.val;
    }

    fn unexpectedTokenError(self: *Parser) !void {
        const text = try std.fmt.allocPrint(self.allocator, "line {d}: {s}", .{ self.token.line, UNEXPECTED_MESSAGE });
        try self.errors.append(self.allocator, text);
        self.failed = true;
    }
};
