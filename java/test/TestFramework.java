// ----------------------------------------------------------------------------
// TestFramework.java —— 极简单元测试框架（零第三方依赖）。
//
// 设计取舍与 cpp/test/test_framework.hpp、go/test/test_framework.go 一致：
//   · 不引入 JUnit 等测试框架：nevext 保持零依赖，javac + java 就能跑；
//   · 失败只累加计数并打印，单个断言失败不影响后续用例；
//   · 支持按用例名子串筛选、-v 详细模式、失败即非零退出码；
//   · show() 与其余实现逐项一致，dump 门禁依赖它的转义规则。
// ----------------------------------------------------------------------------

import java.io.FileDescriptor;
import java.io.FileOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

/** 单个用例的运行上下文：累加断言数与失败数。 */
final class Context {
  final String name;
  int checks;
  int failures;

  Context(String name) {
    this.name = name;
  }
}

interface TestBody {
  void run(Context ctx);
}

final class TestCase {
  final String name;
  final TestBody body;

  TestCase(String name, TestBody body) {
    this.name = name;
    this.body = body;
  }
}

final class TestFramework {
  static final List<TestCase> REGISTRY = new ArrayList<>();

  static void register(String name, TestBody body) {
    REGISTRY.add(new TestCase(name, body));
  }

  /** 把 stdout 固定为 UTF-8，避免 Windows 默认 GBK 让中文输出在每个实现间漂移。 */
  static void useUtf8Stdout() {
    System.setOut(new PrintStream(new FileOutputStream(FileDescriptor.out),
        true, StandardCharsets.UTF_8));
  }

  /**
   * 把控制字符转成可见转义，避免诊断信息把终端刷乱。
   * 与 C++ 侧 EscapeVisible 逐项一致：六个具名控制字符用 \n \r \t \v \b \f，
   * 反斜杠翻倍，其余控制字符 \xNN；非 ASCII 码元原样透传。
   */
  static String show(String s) {
    StringBuilder out = new StringBuilder();
    for (int i = 0; i < s.length(); i++) {
      char c = s.charAt(i);
      switch (c) {
        case '\n':
          out.append("\\n");
          break;
        case '\r':
          out.append("\\r");
          break;
        case '\t':
          out.append("\\t");
          break;
        case '\13':
          out.append("\\v");
          break;
        case '\b':
          out.append("\\b");
          break;
        case '\f':
          out.append("\\f");
          break;
        case '\\':
          out.append("\\\\");
          break;
        default:
          if (c < 0x20 || c == 0x7f) {
            out.append(String.format("\\x%02X", (int) c));
          } else {
            out.append(c);
          }
      }
    }
    return out.toString();
  }

  static String quote(String s) {
    return "\"" + show(s) + "\"";
  }

  static void reportFailure(Context ctx, String label, String detail) {
    ctx.failures++;
    System.out.println("    [FAIL] " + label + "\n           " + detail);
  }

  static void checkTrue(Context ctx, boolean cond, String label) {
    ctx.checks++;
    if (!cond) reportFailure(ctx, label, "期望为真");
  }

  static void checkFalse(Context ctx, boolean cond, String label) {
    ctx.checks++;
    if (cond) reportFailure(ctx, label, "期望为假");
  }

  static void checkEq(Context ctx, Object expected, Object actual, String label) {
    ctx.checks++;
    String expText = String.valueOf(expected);
    String actText = String.valueOf(actual);
    if (!expText.equals(actText)) {
      if (expected instanceof String) expText = quote((String) expected);
      if (actual instanceof String) actText = quote((String) actual);
      reportFailure(ctx, label, "期望 " + expText + "，实际 " + actText);
    }
  }

  static int runAll(String[] argv) {
    String filter = "";
    for (String arg : argv) {
      if ("-v".equals(arg) || "--verbose".equals(arg)) {
        // 详细模式占位：本框架已逐用例打印，保留参数只为兼容
      } else if (!arg.isEmpty()) {
        filter = arg;
      }
    }

    int caseFailed = 0;
    int casePassed = 0;
    int totalChecks = 0;
    int totalFailures = 0;

    System.out.println("==== nevext Java 单元测试 ====");
    for (TestCase tc : REGISTRY) {
      if (!filter.isEmpty() && !tc.name.contains(filter)) continue;
      Context ctx = new Context(tc.name);
      System.out.println("[ RUN  ] " + tc.name);
      try {
        tc.body.run(ctx);
      } catch (Throwable t) {
        ctx.failures++;
        System.out.println("    [FAIL] 用例抛出异常: " + t);
      }
      totalChecks += ctx.checks;
      totalFailures += ctx.failures;
      if (ctx.failures != 0) {
        caseFailed++;
        System.out.println("[ FAIL ] " + tc.name + "   失败断言 "
            + ctx.failures + "/" + ctx.checks);
      } else {
        casePassed++;
        System.out.println("[  OK  ] " + tc.name + "   " + ctx.checks + " 个断言通过");
      }
    }

    System.out.println("--------------------------------------------------");
    System.out.println("用例: " + (casePassed + caseFailed) + "，通过: " + casePassed
        + "，失败: " + caseFailed);
    System.out.println("断言: " + totalChecks + "，失败: " + totalFailures);
    if (caseFailed != 0) {
      System.out.println("结果: 失败");
      return 1;
    }
    System.out.println("结果: 全部通过");
    return 0;
  }
}
