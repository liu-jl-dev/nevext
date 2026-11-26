# Nevext Java 使用指南

本指南介绍 Java 实现（Java 11+）的集成方式与 API 用法。关于语言本身的
语法规则，请先阅读[语法概述](./overview.md)；行为与 C++ 参考实现逐条一致，
并由 60 条跨实现通用语料与 dump 门禁守护（见
[跨实现通用测试计划](./test-plan.md)）。

## 集成

零依赖单文件：`java/nevext/Nevext.java`。拷进工程任意目录，保持 `nevext`
包名即可（目录结构为 `<你的源码根>/nevext/Nevext.java`）：

```java
import nevext.Nevext;

public class Demo {
  public static void main(String[] args) {
    Nevext.Lexer lexer = new Nevext.Lexer("windowSize 1280, 720;");
    Nevext.Parser parser = new Nevext.Parser(lexer);
    Nevext.ParseResult res = parser.parseProgram();

    if (res.err == Nevext.Result.Error) {
      for (String e : lexer.errors) System.out.println(e);
      for (String e : parser.errors) System.out.println(e);
    }
    for (Nevext.Statement stmt : res.val) {
      for (String s : stmt.strings) System.out.print(s + " ");
      System.out.println();
    }
    // windowSize 1280 720
  }
}
```

编译时需要 UTF-8 源文件编码（库内注释含中文）：

```bash
javac -encoding UTF-8 --release 11 -d out nevext/Nevext.java Demo.java
java -cp out Demo
```

要点：

- **Java 11+**，只用标准库，无 Maven / Gradle / 第三方依赖；
- 单文件只有一个顶层 public 类 `Nevext`，其余类型都是它的静态嵌套类，
  使用处写 `Nevext.Lexer` / `Nevext.Parser`，与 GDScript / Lua 的形状一致；
- 字符串是 **UTF-16 码元序列**：中文与 emoji 可直接处理，无需转码；非 BMP
  字符占 2 个 `char`（与 C++ / Node.js / C# 同属 X2 阵营）；
- 采用「完整字符串 + 游标」扫描，整体 O(n)；
- 版本常量 `Nevext.VERSION` 与 [更新日志](../../CHANGELOG.md)、git tag
  同步更新。

## API 参考

所有类型都在 `nevext.Nevext` 下；类型名 PascalCase，成员名 camelCase。

### 枚举与常量

| 名称 | 说明 |
| --- | --- |
| `TokenType` | `Unexpected`(0) / `EndOfFile`(1) / `RawStr`(2) / `QuotedStr`(3) / `Sep`(4) |
| `Result` | `Success`(0) / `Error`(1)；十套一致 |
| `VERSION` | 库版本字符串 |
| `UNCLOSED_MESSAGE` / `INVALID_ESCAPE_MESSAGE` / `UNEXPECTED_MESSAGE` | 三条错误消息，与 C++ 逐字一致（含句号后的空格） |

### Token / Statement / ParseResult

| 类型 | 字段 |
| --- | --- |
| `Token` | `type: TokenType` · `line: int` · `literal: String`（EOF / Unexpected 时为空串） |
| `Statement` | `line: int`（语句起始行号）· `strings: List<String>` |
| `ParseResult` | `err: Result` · `val: List<Statement>` |
| `EscapeOutcome` | `err: Result` · `val: String` · `reason: String`（unclosed / invalid / 空串） |

### Lexer

| 成员 | 说明 |
| --- | --- |
| `new Nevext.Lexer(String code)` | 构造，收源码字符串 |
| `reset(String code)` | 复用同一对象解析新输入：行号归 1、游标归零、清 errors |
| `nextToken()` | 返回 `Token`；输入耗尽后重复调用一直得到 EndOfFile |
| `line` | 公开字段，当前物理行号（1 起） |
| `errors` | `List<String>`，格式 `line N: msg`，只收词法错误 |

### Parser

| 成员 | 说明 |
| --- | --- |
| `new Nevext.Parser(Lexer lexer)` | 构造并绑定词法器，默认转义函数 `nevextEscape` |
| `new Nevext.Parser(Lexer lexer, EscapeFunc f)` | 构造并指定转义函数 |
| `parseProgram()` / `parseProgram(boolean pauseWhenError)` | 返回 `ParseResult`；默认 `true`，遇第一个错误即停；`false` 尽力恢复 |
| `reset(Lexer lexer)` / `reset(Lexer lexer, EscapeFunc f)` | 换绑词法器、清错误；不传 f 时保持当前转义函数 |
| `escapeFunc` | 公开字段，可随时替换（接口 `EscapeFunc`，函数式接口，可传方法引用） |
| `errors` | `List<String>`，语法 / 转义错误 |

### 转义展开

`Nevext.nevextEscape(src)` / `jsonEscape(src)` / `nullEscape(src)` /
`expandEscapes(src)` 均返回 `EscapeOutcome`；`reason` 取 `unclosed` / `invalid` /
空串，失败时 `val` 保留已展开前缀。默认表为 classic 九项加码点转义
（`\` + `u` + 四位十六进制）；严格 JSON 表不含 `\'`、`\v`，多 `\/`。

## 已知差异

| # | 差异 | 说明 |
| --- | --- | --- |
| X2 | UTF-16 码元计数 | emoji 在 Java 是 2 个 `char`，Python 是 1 码点，Lua / Go / Rust / Zig 按 UTF-8 字节；内容相等，长度不等 |
| D-9 | 代理码点可表达 | `char` 可容纳单个代理码元，与 C++ / JS / C# 一致；Go 落 U+FFFD，Rust / Lua / Zig 报非法。跨实现对拍只用非代理码点 |
| — | 单文件多类型 | Java 规则所限，type 前面要写 `Nevext.` 前缀 |

详见 [API Reference](api-reference.md) 与 [Java 测试计划](../../java/docs/test-plan.md)。

## 运行示例

```bash
java\test.cmd                       # 全部测试（自动编译到 java/.build）
java\test.cmd Conformance.C0        # 筛选
java\test.cmd --dump                # 语料 dump
java\demo.cmd                       # 内置示例
java\demo.cmd 某文件.txt            # 解析指定文件（UTF-8）
```

无参数时解析内置示例；传入文件路径则解析该文件（UTF-8）。
退出码：`0` 解析成功，`1` 有词法 / 语法错误，`2` 文件打不开。
