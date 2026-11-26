# Java 实现私有测试计划

> 适用范围：`java/nevext/Nevext.java`（Java 11+，单文件）
> 测试代码目录：`java/test/`
> **跨实现通用语料不在本文档**：十套共用的 60 条语料见
> `docs/zh-cn/test-plan.md`，落地在 `java/test/TestConformance.java`。
> 本文档只描述 Java 私有的 Impl 套件与实现要点。
> 文档最后更新：2026-11-26（新增 Java 实现，66 用例 / 487 断言）

## 1. 目录结构

```
java/
├── nevext/Nevext.java          # 库本体，单文件（package nevext）
├── test/
│   ├── TestMain.java           # 入口：筛选 / --dump
│   ├── TestFramework.java      # 零依赖断言框架 + show()
│   ├── TestConformance.java    # 60 条通用语料
│   └── TestImpl.java           # Java 私有用例（JV-01 ~ JV-06）
├── demo/Demo01.java            # 示例程序（四条路径）
├── docs/test-plan.md           # 本文档
├── test.cmd / demo.cmd         # Windows 便捷入口（编译到 .build 后运行）
└── .build/                     # 编译产物（gitignore）
```

## 2. 运行

```bash
java\test.cmd                       # 全部用例（自动编译）
java\test.cmd Conformance.C0        # 按子串筛选
java\test.cmd --dump                # 语料 dump
java\demo.cmd                       # 内置示例
java\demo.cmd 某文件.txt            # 解析指定文件（UTF-8）
```

手工编译（任意平台）：

```bash
javac -encoding UTF-8 --release 11 -d <classes> \
      java/nevext/Nevext.java java/test/*.java
java -cp <classes> TestMain
```

**当前基线（OpenJDK 26）**：66 用例 / 487 断言全部通过。
其中 60 个是跨实现通用语料，6 个是 Java 私有（见下表）。

## 3. Java 私有用例

| ID | 名称 | 覆盖 |
| --- | --- | --- |
| JV-01 | `Impl.ResetAreReusable` | Lexer/Parser reset 后对象复用 |
| JV-02 | `Impl.PathologicalInputsTerminate` | 病态串每个前缀均在阈值内扫到 EOF |
| JV-03 | `Impl.LongRawTokenIsComplete` | 1000 字符长裸串完整产出 |
| JV-04 | `Impl.ManyStatementsAreAllParsed` | 500 条语句全部解析 |
| JV-05 | `Impl.SurrogatePairCodeUnits` | 非 BMP 字符占 2 个 UTF-16 码元（X2 / D-9） |
| JV-06 | `Impl.InjectEscapeIsHonored` | 注入 `nullEscape` 后不展开转义 |

## 4. 实现要点与坑位

| # | 事项 | 处置 |
| --- | --- | --- |
| 1 | 字符串模型 | Java `String` / `char` 是 UTF-16 码元序列：非 BMP 字符占 2 个 `char`，与 C++ / Node.js / C# 同属 X2 阵营；内容按 UTF-16 码元对齐，跨实现语料只断言内容相等 |
| 2 | 代理码点 | `char` 可容纳单个代理码元，`\u` 加四位十六进制的代理值原样落盘，与 C++ 一致（D-9）；Go 落 U+FFFD，Rust / Lua / Zig 报非法 |
| 3 | Java 源码的 Unicode 预处理 | 编译器在词法分析前展开 `\uXXXX`；语料里要表达 nevext 数据中的字面反斜杠 u 序列必须写双反斜杠（`\\u4e2d`），否则会变成真实汉字 |
| 4 | 垂直制表符 | Java 没有 `\v` 字符串转义，源码统一写 `\13`（八进制）；`show()` 里同理 |
| 5 | 单文件多类型 | Java 要求 public 类名与文件名一致，因此只有一个顶层 public 类 `Nevext`，其余类型都是它的 static 嵌套类；外面写 `Nevext.Lexer` / `Nevext.Parser` |
| 6 | stdout 编码 | Windows 默认 GBK 会让中文 demo 输出与其他实现不一致；测试与 demo 都显式把 stdout 设为 UTF-8 PrintStream |
| 7 | 源文件编码 | 注释含中文，`javac` 必须加 `-encoding UTF-8`；`test.cmd` / `demo.cmd` 已固化 |
| 8 | 最低版本 | `--release 11` 编译；用到 `PrintStream(OutputStream, boolean, Charset)`（Java 10+） |
| 9 | demo 参数 | `demo.cmd` 编译后回到调用方 cwd 再运行，保持相对文件路径参数的语义 |
| 10 | 错误兜底分支 | 没有 `exception: line N: undefined token type` 不可达分支（与 C++ / Rust / Zig 一致，见 D-8） |
| 11 | 版本落点 | `public static final String VERSION = "0.4.0"` 是第 15 个落点，由 `tools/check_version.py` 守护 |

## 5. 格式化

无第三方格式化器；沿用仓库内 C++ `.clang-format` 的 2 空格缩进、80 列宽度风格。
`javac --release 11` 无警告；`-Xlint:all` 仅提示测试代码的辅助类与文件名不同
（auxiliaryclass，四个测试类共用一个 package-private 框架文件），不影响编译与运行。
