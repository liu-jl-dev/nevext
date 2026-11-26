# Nevext Zig 使用指南

本指南介绍 Zig 实现（Zig 0.17+）的集成方式与 API 用法。关于语言本身的
语法规则，请先阅读[语法概述](./overview.md)；行为与 C++ 参考实现逐条一致，
并由 60 条跨实现通用语料与 dump 门禁守护（见
[跨实现通用测试计划](./test-plan.md)）。

## 集成

零依赖单文件。用 `build.zig` 暴露为模块：

```zig
const nevext = b.addModule("nevext", .{
    .root_source_file = b.path("nevext/nevext.zig"),
    .target = target,
    .optimize = optimize,
});
```

使用处 `@import("nevext")` 即可，也可以直接把 `nevext.zig` 拷进工程并
`@import` 相对路径。

```zig
const std = @import("std");
const nevext = @import("nevext");

pub fn main(init: std.process.Init) !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var lexer = nevext.Lexer.init(allocator, "windowSize 1280, 720;");
    defer lexer.deinit();
    var parser = nevext.Parser.init(allocator);
    defer parser.deinit();

    const res = try parser.parseProgram(&lexer, true);
    if (res.err == .Error) {
        for (parser.errors.items) |e| std.debug.print("{s}\n", .{e});
    }
    for (res.val) |stmt| {
        for (stmt.strings) |s| std.debug.print("{s} ", .{s});
    }
    // windowSize 1280 720
}
```

要点：

- **Zig 0.17+**，零第三方依赖；
- 字符串是 **UTF-8 字节序列**（`[]const u8`）：本语法的全部结构字符都在
  ASCII 区间，UTF-8 多字节字符不可能包含它们，因此按字节扫描与 C++ 的
  UTF-16 码元扫描行为完全等价，中文与 emoji 原样保留，无需转码；
- **所有产物都是输入串上的切片**，输入必须活得比解析结果久；需要长期
  保存时用 `allocator.dupe` 自行拷贝。动态容器由调用方传入 allocator；
- 结果枚举叫 **`Status`**，避免与 `std` 里的 `Result` 混淆；`Parser`
  不绑定词法器（同 Rust），`parseProgram(&lexer, pause_when_error)` 每次显式传入；
- 版本常量 `nevext.VERSION` 与 [更新日志](../../CHANGELOG.md)、git tag
  同步更新。

## API 参考

所有类型和函数都在 `nevext` 模块下，命名用 snake_case。

### 枚举与常量

| 名称 | 说明 |
| --- | --- |
| `TokenType` | `Unexpected`(0) / `EndOfFile`(1) / `RawStr`(2) / `QuotedStr`(3) / `Sep`(4) |
| `Status` | `Success`(0) / `Error`(1)；十套一致 |
| `VERSION` | 库版本字符串 |
| `UNCLOSED_MESSAGE` / `INVALID_ESCAPE_MESSAGE` / `UNEXPECTED_MESSAGE` | 三条错误消息，与 C++ 逐字一致（含句号后的空格） |

### Token / Statement / ParseResult

| 类型 | 字段 |
| --- | --- |
| `Token` | `kind: TokenType` · `line: usize` · `literal: []const u8`（输入切片；EOF / Unexpected 时为空串） |
| `Statement` | `line: usize` · `strings: []const []const u8` |
| `ParseResult` | `err: Status` · `val: []const Statement` |

### Lexer

| 成员 | 说明 |
| --- | --- |
| `Lexer.init(allocator, code)` | 构造，收 `[]const u8`；内部不分配，只持有切片 |
| `reset(code)` | 复用同一对象解析新输入：行号归 1、游标归零、清 errors |
| `nextToken()` | 返回 `Token`；输入耗尽后重复调用一直得到 EndOfFile |
| `errors` | `std.ArrayList([]const u8)`，格式 `line N: msg`，只收词法错误 |
| `deinit()` | 释放 errors 容器（调用方负责） |

### Parser

| 成员 | 说明 |
| --- | --- |
| `Parser.init(allocator)` | 构造，默认转义函数 `nevextEscape` |
| `Parser.withEscape(allocator, f)` | 指定转义函数（`nullEscape` / `jsonEscape` 或自定义） |
| `parseProgram(&lexer, pause_when_error)` | 返回 `!ParseResult`；`true` 时遇第一个错误即停，`false` 尽力恢复 |
| `reset()` | 清错误容器与内部游标；转义函数保持不变 |
| `errors` | `std.ArrayList([]const u8)`，语法 / 转义错误 |

### 转义展开

`nevextEscape(allocator, src)` / `jsonEscape(allocator, src)` /
`nullEscape(allocator, src)` / `expandEscapes(allocator, src)` 均返回
`EscapeOutcome { err, val, reason }`，`reason` 取 `"unclosed"` / `"invalid"` / `""`，
失败时 `val` 保留已展开前缀。

## 已知差异

| # | 差异 | 说明 |
| --- | --- | --- |
| ZI1 | 元素数按字节计 | 非 BMP 字符在 Zig 是 4 字节、C++ 是 2 个 UTF-16 码元、Python 是 1 码点；内容相等，长度不等 |
| ZI2 | 代理码点无法表达 | Zig 的 `\u{...}` 只接受 Unicode scalar value；C++ 允许代理码元落盘。跨实现对拍只用非代理码点 |
| — | 显式 allocator | 语言使然；库函数签名比其他九套多一个 allocator 参数 |

详见 [API Reference](api-reference.md) 与 [Zig 测试计划](../../zig/docs/test-plan.md)。

## 运行示例

```bash
zig build --build-file build.zig --prefix .zig-out   # 构建
zig\test.cmd                                        # 全部测试
zig\test.cmd Conformance.C0                         # 筛选
zig\test.cmd --dump                                 # 语料 dump
zig\demo.cmd                                        # 内置示例
zig\demo.cmd 某文件.txt                             # 解析指定文件（UTF-8）
```

无参数时解析内置示例；传入文件路径则解析该文件（UTF-8）。
退出码：`0` 解析成功，`1` 有词法 / 语法错误，`2` 文件打不开。
