# Zig 实现私有测试计划

> 适用范围：`zig/nevext/nevext.zig`（Zig 0.17+，单文件）
> 测试代码目录：`zig/test/`
> **跨实现通用语料不在本文档**：九套共用的 60 条语料见
> `docs/zh-cn/test-plan.md`，落地在 `zig/test/test_conformance.zig`。
> 本文档只描述 Zig 私有的 Impl 套件与实现要点。
> 文档最后更新：2026-11-22（新增 Zig 实现，66 用例 / 458 断言）

## 1. 目录结构

```
zig/
├── nevext/nevext.zig          # 库本体，单文件
├── test/
│   ├── test_main.zig          # 入口：筛选 / --dump / 框架自检
│   ├── test_framework.zig     # 零依赖断言框架 + show()
│   ├── test_conformance.zig   # 60 条通用语料
│   └── test_impl.zig          # Zig 私有用例（ZI-01 ~ ZI-06）
├── demo/demo01.zig            # 示例程序（四条路径）
├── docs/test-plan.md          # 本文档
├── build.zig                  # 构建入口（test / demo 两个 step）
├── test.cmd / demo.cmd
```

## 2. 运行

```bash
zig build --build-file build.zig --prefix .zig-out          # 构建
.zig-out/bin/nevext_test.exe                               # 全部用例
.zig-out/bin/nevext_test.exe Conformance.C0                 # 按子串筛选
.zig-out/bin/nevext_test.exe --dump                         # 语料 dump
zig\test.cmd                                               # Windows 便捷入口
```

**当前基线（Zig 0.17.1）**：66 用例 / 458 断言全部通过。
其中 60 个是跨实现通用语料，6 个是 Zig 私有（见下表）。

## 3. Zig 私有用例

| ID | 名称 | 覆盖 |
| --- | --- | --- |
| ZI-01 | `Impl.ResetIsReusable` | Lexer/Parser reset 后对象复用 |
| ZI-02 | `Impl.PathologicalInputsTerminate` | 13 种病态输入均终止（未闭合注释/引号/反斜杠） |
| ZI-03 | `Impl.LongRawTokenIsComplete` | 4096 字节长裸串完整产出 |
| ZI-04 | `Impl.ManyStatementsAreAllParsed` | 500 条语句全部解析 |
| ZI-05 | `Impl.ArbitraryBytesPreserved` | `\x80\xff` 任意字节原样保留（ZI1） |
| ZI-06 | `Impl.InjectEscapeIsHonored` | 注入 `nullEscape` 后不展开转义 |

## 4. 实现要点与坑位

| # | 事项 | 处置 |
| --- | --- | --- |
| 1 | 字符串模型 | `[]const u8` 是 UTF-8 字节序列；结构字符全 ASCII，按字节扫描与 C++ UTF-16 码元扫描等价。元素计数按字节（**ZI1**，对应 X2 / LU1 / GO1 / RS1） |
| 2 | 代理码点 | Zig 的 `\u{...}` 只接受 Unicode scalar value，`\u{D800}` 编译不过；C++ 的 `u"\uD800"` 可落代理码元（**ZI2**，同 RS2）。跨实现语料只用非代理码点 |
| 3 | 两层 `\u` 转义 | 源码转义 `\u{4e2d}` 由编译器展开；nevext 输入数据里的 `\u4e2d` 由 Parser 展开，语料中必须写 `\\u4e2d`（双反斜杠） |
| 4 | 字面量转义 | Zig 字面量不支持 `\v` `\b` `\f`，源码里改写成 `\x0b` `\x08` `\x0c` |
| 5 | stdout 缓冲 | 0.15+ 的 writer 有缓冲，**必须 `flush()`**，否则一个字都打不出来 |
| 6 | 参数获取 | `std.process.argsAlloc` 已移除；用 `std.process.Args.Iterator.initAllocator(init.minimal.args, allocator)` |
| 7 | 文件读取 | `file.readToEndAlloc` 已移除；用 `file.stat(init.io)` + `file.reader(init.io, &buf)` + `reader.interface.readAllocAll` |
| 8 | 关键字冲突 | `test` 是 Zig 关键字，词法器里的方法叫 `starts()` 而不是 `test()` |
| 9 | 嵌套函数捕获 | Zig 嵌套函数不能捕获外层局部变量；语料注册用统一入口 `checkCaseByName` 从 `ctx.name` 取 ID |
| 10 | 所有权 | `run()` 返回的错误列表必须 `toOwnedSlice` 转移所有权，否则 `deinit` 后是悬垂切片 |
| 11 | 版本落点 | `pub const VERSION = "0.4.0"` 是第 14 个落点，由 `tools/check_version.py` 守护 |

## 5. 格式化

```bash
zig fmt zig/nevext/nevext.zig zig/test/*.zig zig/demo/*.zig zig/build.zig
zig fmt --check ...   # CI / 提交前检查
```

Zig 自带格式化器，无配置文件（与 C++ 的 `.clang-format` 不同）。
