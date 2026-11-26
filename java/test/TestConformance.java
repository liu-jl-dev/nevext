// ----------------------------------------------------------------------------
// TestConformance.java —— 跨实现通用语料测试（60 条，A01 ~ H04）。
//
// 语料与期望值定义在 docs/zh-cn/test-plan.md 第 3 节；各实现必须完全一致：
// ID、输入、pause 开关、期望的返回值 / 产物 / 错误序列。本文件只做「驱动」。
//
// 输入与期望串一律用 Java 转义书写：\n \r \t \13(垂直制表) \b \f \\ \" \'。
// 非 ASCII 写通用字符名（Java 编译器在词法分析前展开），避免源文件编码差异。
// 注意 nevext 输入数据里的「反斜杠 u + 四位十六进制」必须写成 \\uXXXX——
// 双反斜杠让第一个反斜杠不再是 eligible，编译器不会把它当 Unicode 转义。
// ----------------------------------------------------------------------------

import java.util.ArrayList;
import java.util.List;

import nevext.Nevext;

final class StmtSpec {
  final int line;
  final String[] strings;

  StmtSpec(int line, String... strings) {
    this.line = line;
    this.strings = strings;
  }
}

final class ErrSpec {
  final int line;
  final String kind;

  ErrSpec(int line, String kind) {
    this.line = line;
    this.kind = kind;
  }
}

final class CaseSpec {
  final String id;
  final String src;
  final boolean ok;
  final boolean pause;
  final StmtSpec[] prog;
  final ErrSpec[] errs;

  CaseSpec(String id, String src, boolean ok, boolean pause,
      StmtSpec[] prog, ErrSpec[] errs) {
    this.id = id;
    this.src = src;
    this.ok = ok;
    this.pause = pause;
    this.prog = prog;
    this.errs = errs;
  }
}

final class TestConformance {
  static StmtSpec st(int line, String... strings) {
    return new StmtSpec(line, strings);
  }

  static ErrSpec er(int line, String kind) {
    return new ErrSpec(line, kind);
  }

  static final List<CaseSpec> CASES = new ArrayList<>();

  static {
    // ---- A 组 程序骨架与语句切分
    CASES.add(new CaseSpec("A01", "", true, true, new StmtSpec[0], new ErrSpec[0]));
    CASES.add(new CaseSpec("A02", "abc", true, true,
        new StmtSpec[] {st(1, "abc")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("A03", "a, b\tc", true, true,
        new StmtSpec[] {st(1, "a", "b", "c")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("A04", "a b; c d; e", true, true,
        new StmtSpec[] {st(1, "a", "b"), st(1, "c", "d"), st(1, "e")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("A05", "a; b", true, true,
        new StmtSpec[] {st(1, "a"), st(1, "b")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("A06", ";;;a;", true, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("A07", "a,,b", true, true,
        new StmtSpec[] {st(1, "a", "b")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("A08", "  \t\n ", true, true,
        new StmtSpec[0], new ErrSpec[0]));
    CASES.add(new CaseSpec("A09", "a b\nc d;", true, true,
        new StmtSpec[] {st(1, "a", "b", "c", "d")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("A10", "windowSize 1280, 720;", true, true,
        new StmtSpec[] {st(1, "windowSize", "1280", "720")}, new ErrSpec[0]));
    // ---- B 组 引号串
    CASES.add(new CaseSpec("B01", "\"hello world\" x", true, true,
        new StmtSpec[] {st(1, "hello world", "x")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("B02", "'abc'", true, true,
        new StmtSpec[] {st(1, "abc")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("B03", "\"\" z", true, true,
        new StmtSpec[] {st(1, "", "z")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("B04", "'a' \"b\" c", true, true,
        new StmtSpec[] {st(1, "a", "b", "c")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("B05", "'\"' \"'\"", true, true,
        new StmtSpec[] {st(1, "\"", "'")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("B06", "\"a\"b", true, true,
        new StmtSpec[] {st(1, "a", "b")}, new ErrSpec[0]));
    // ---- C 组 转义（只在语法层对 QuotedStr 展开；默认 nevextEscape：九项 + 码点转义）
    CASES.add(new CaseSpec("C01", "\"a\\nb\"", true, true,
        new StmtSpec[] {st(1, "a\nb")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("C02", "\"\\n\\r\\t\\v\\b\\f\"", true, true,
        new StmtSpec[] {st(1, "\n\r\t\13\b\f")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("C03", "\"a\\\\\"", true, true,
        new StmtSpec[] {st(1, "a\\")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("C04", "\"ab\\\"cd\"", true, true,
        new StmtSpec[] {st(1, "ab\"cd")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("C05", "'a\\qb'", false, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[] {er(1, "InvalidEscape")}));
    CASES.add(new CaseSpec("C06", "\"a\\qb\"; c", false, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[] {er(1, "InvalidEscape")}));
    CASES.add(new CaseSpec("C07", "\"a\\qb\"; c", false, false,
        new StmtSpec[] {st(1, "a"), st(1, "c")}, new ErrSpec[] {er(1, "InvalidEscape")}));
    // X1：转义表里没有「反斜杠 + 换行」，串内续行写法最终报非法转义
    CASES.add(new CaseSpec("C08", "\"a\\\nb\"", false, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[] {er(1, "InvalidEscape")}));
    CASES.add(new CaseSpec("C09", "\"x\\ny\\tz\"", true, true,
        new StmtSpec[] {st(1, "x\ny\tz")}, new ErrSpec[0]));
    // ---- C 组 码点转义（v0.4.0；大小写 hex 均可）
    CASES.add(new CaseSpec("C10", "\"a\\/b\"", false, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[] {er(1, "InvalidEscape")}));
    CASES.add(new CaseSpec("C11", "\"\\u4e2d\\u6587\"", true, true,
        new StmtSpec[] {st(1, "\u4e2d\u6587")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("C12", "\"\\u4E2D\"", true, true,
        new StmtSpec[] {st(1, "\u4e2d")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("C13", "\"a\\ub\"", false, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[] {er(1, "InvalidEscape")}));
    CASES.add(new CaseSpec("C14", "'a\\'b'", true, true,
        new StmtSpec[] {st(1, "a'b")}, new ErrSpec[0]));
    // ---- D 组 裸串边界（裸串不展开转义）
    CASES.add(new CaseSpec("D01", "a\\b", true, true,
        new StmtSpec[] {st(1, "a\\b")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("D02", "a\\nb", true, true,
        new StmtSpec[] {st(1, "a\\nb")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("D03", "a\\qb", true, true,
        new StmtSpec[] {st(1, "a\\qb")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("D04", "a\"b", false, true,
        new StmtSpec[] {st(1, "a")},
        new ErrSpec[] {er(1, "UnclosedString"), er(1, "UnexpectedToken")}));
    CASES.add(new CaseSpec("D05", "a\"b", false, false,
        new StmtSpec[] {st(1, "a"), st(1, "b")},
        new ErrSpec[] {er(1, "UnclosedString"), er(1, "UnexpectedToken")}));
    CASES.add(new CaseSpec("D06", "a'b", false, false,
        new StmtSpec[] {st(1, "a"), st(1, "b")},
        new ErrSpec[] {er(1, "UnclosedString"), er(1, "UnexpectedToken")}));
    CASES.add(new CaseSpec("D07", "a//comment", true, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("D08", "a/**/ b", true, true,
        new StmtSpec[] {st(1, "a", "b")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("D09", "\"a//b\"", true, true,
        new StmtSpec[] {st(1, "a//b")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("D10", "a\bb", true, false,
        new StmtSpec[] {st(1, "a\bb")}, new ErrSpec[0]));
    // ---- E 组 注释（未闭合的多行注释不是错误）
    CASES.add(new CaseSpec("E01", "// only comment", true, true,
        new StmtSpec[0], new ErrSpec[0]));
    CASES.add(new CaseSpec("E02", "/* c1\nc2 */ d", true, true,
        new StmtSpec[] {st(2, "d")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("E03", "a /* xx", true, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("E04", "a /* x\nb; c;", true, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("E05", "/**/a", true, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("E06", "a //c1\n/* c2 */ b", true, true,
        new StmtSpec[] {st(1, "a", "b")}, new ErrSpec[0]));
    // ---- F 组 行号
    CASES.add(new CaseSpec("F01", "a;\nb;\nc;", true, true,
        new StmtSpec[] {st(1, "a"), st(2, "b"), st(3, "c")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("F02", "a;\r\nb;", true, true,
        new StmtSpec[] {st(1, "a"), st(2, "b")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("F03", "\"a\nb\"; c;", true, true,
        new StmtSpec[] {st(1, "a\nb"), st(2, "c")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("F04", "\"a\\\nb\"; c;", false, true,
        new StmtSpec[] {st(1, "a")}, new ErrSpec[] {er(1, "InvalidEscape")}));
    // 词法错误报在串结束行，语法错误报在串起始行
    CASES.add(new CaseSpec("F05", "a \"b\nc", false, true,
        new StmtSpec[] {st(1, "a")},
        new ErrSpec[] {er(2, "UnclosedString"), er(1, "UnexpectedToken")}));
    // ---- G 组 错误与错误恢复
    CASES.add(new CaseSpec("G01", "a \"bc", false, true,
        new StmtSpec[] {st(1, "a")},
        new ErrSpec[] {er(1, "UnclosedString"), er(1, "UnexpectedToken")}));
    CASES.add(new CaseSpec("G02", "a \"bc", false, false,
        new StmtSpec[] {st(1, "a"), st(1, "bc")},
        new ErrSpec[] {er(1, "UnclosedString"), er(1, "UnexpectedToken")}));
    CASES.add(new CaseSpec("G03", "\"a\\qb\" \"c\\qd\"; e", false, false,
        new StmtSpec[] {st(1, "a", "c"), st(1, "e")},
        new ErrSpec[] {er(1, "InvalidEscape"), er(1, "InvalidEscape")}));
    CASES.add(new CaseSpec("G04", "\"abc", false, true, new StmtSpec[0],
        new ErrSpec[] {er(1, "UnclosedString"), er(1, "UnexpectedToken")}));
    CASES.add(new CaseSpec("G05", "\"a\nb", false, true, new StmtSpec[0],
        new ErrSpec[] {er(2, "UnclosedString"), er(1, "UnexpectedToken")}));
    // ---- H 组 编码与其它
    CASES.add(new CaseSpec("H01", "a;\"b\";c", true, true,
        new StmtSpec[] {st(1, "a"), st(1, "b"), st(1, "c")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("H02", "\"\uD83D\uDE00\" x", true, true,
        new StmtSpec[] {st(1, "\uD83D\uDE00", "x")}, new ErrSpec[0]));
    CASES.add(new CaseSpec("H03", "\"", false, true, new StmtSpec[0],
        new ErrSpec[] {er(1, "UnclosedString"), er(1, "UnexpectedToken")}));
    CASES.add(new CaseSpec("H04",
        "\u6d77\u4e0a\u751f\u660e\u6708 \u5929\u6daf\u5171\u6b64\u65f6",
        true, true,
        new StmtSpec[] {st(1, "\u6d77\u4e0a\u751f\u660e\u6708", "\u5929\u6daf\u5171\u6b64\u65f6")},
        new ErrSpec[0]));
  }

  /** 一次完整解析的结果。 */
  static final class RunOut {
    final Nevext.Result result;
    final List<Nevext.Statement> prog;
    final List<String> lexErrors;
    final List<String> parseErrors;

    RunOut(Nevext.Result result, List<Nevext.Statement> prog,
        List<String> lexErrors, List<String> parseErrors) {
      this.result = result;
      this.prog = prog;
      this.lexErrors = lexErrors;
      this.parseErrors = parseErrors;
    }
  }

  static RunOut run(String src, boolean pauseWhenError) {
    Nevext.Lexer lexer = new Nevext.Lexer(src);
    Nevext.Parser parser = new Nevext.Parser(lexer);
    Nevext.ParseResult res = parser.parseProgram(pauseWhenError);
    return new RunOut(res.err, res.val, lexer.errors, parser.errors);
  }

  /** 错误消息 → 语义种类；词法错误在前，语法错误在后。 */
  static String kindOf(String msg) {
    if (msg.contains("unclosed string literal")) return "UnclosedString";
    if (msg.contains("invalid escape character")) return "InvalidEscape";
    if (msg.contains("unexpected token")) return "UnexpectedToken";
    return "RAW(" + msg + ")";
  }

  static int lineOf(String msg) {
    int pos = msg.indexOf("line ");
    if (pos < 0) return -1;
    StringBuilder digits = new StringBuilder();
    for (int i = pos + 5; i < msg.length(); i++) {
      char ch = msg.charAt(i);
      if (ch < '0' || ch > '9') break;
      digits.append(ch);
    }
    if (digits.length() == 0) return -1;
    return Integer.parseInt(digits.toString());
  }

  static List<String> semErrors(RunOut out) {
    List<String> res = new ArrayList<>();
    List<String> all = new ArrayList<>(out.lexErrors);
    all.addAll(out.parseErrors);
    for (String e : all) res.add(lineOf(e) + ":" + kindOf(e));
    return res;
  }

  static CaseSpec findCase(String id) {
    for (CaseSpec c : CASES) if (c.id.equals(id)) return c;
    return null;
  }

  static void checkCase(Context ctx, String caseID) {
    CaseSpec want = findCase(caseID);
    if (want == null) {
      ctx.failures++;
      System.out.println("    [FAIL] 语料里没有这条用例: " + caseID);
      return;
    }
    RunOut out = run(want.src, want.pause);

    String wantResult = want.ok ? "Success" : "Error";
    String gotResult = out.result == Nevext.Result.Success ? "Success" : "Error";
    TestFramework.checkEq(ctx, wantResult, gotResult, "返回值");

    TestFramework.checkEq(ctx, want.prog.length, out.prog.size(), "语句数");
    for (int i = 0; i < out.prog.size() && i < want.prog.length; i++) {
      TestFramework.checkEq(ctx, want.prog[i].line, out.prog.get(i).line,
          "语句[" + i + "]行号");
      TestFramework.checkEq(ctx, want.prog[i].strings.length,
          out.prog.get(i).strings.size(), "语句[" + i + "]字符串数");
      for (int j = 0; j < out.prog.get(i).strings.size()
          && j < want.prog[i].strings.length; j++) {
        TestFramework.checkEq(ctx, want.prog[i].strings[j],
            out.prog.get(i).strings.get(j),
            "语句[" + i + "]字符串[" + j + "]");
      }
    }

    List<String> got = semErrors(out);
    List<String> exp = new ArrayList<>();
    for (ErrSpec e : want.errs) exp.add(e.line + ":" + e.kind);
    TestFramework.checkEq(ctx, exp.size(), got.size(), "错误数");
    for (int i = 0; i < got.size() && i < exp.size(); i++) {
      TestFramework.checkEq(ctx, exp.get(i), got.get(i), "错误[" + i + "]");
    }
  }

  /** dump 用：show 已把反斜杠翻倍；在其之后再转义引号才是安全的。 */
  static String quoteDump(String s) {
    return s.replace("\"", "\\\"");
  }

  static void dumpConformance() {
    for (CaseSpec c : CASES) {
      RunOut out = run(c.src, c.pause);
      StringBuilder parts = new StringBuilder();
      for (Nevext.Statement stmt : out.prog) {
        if (parts.length() > 0) parts.append('|');
        StringBuilder quoted = new StringBuilder();
        for (String s : stmt.strings) {
          if (quoted.length() > 0) quoted.append(',');
          quoted.append('"').append(quoteDump(TestFramework.show(s))).append('"');
        }
        parts.append(stmt.line).append(":[").append(quoted).append(']');
      }
      System.out.println(c.id + "|"
          + (out.result == Nevext.Result.Success ? "OK" : "Err")
          + "|" + parts + "|" + String.join(",", semErrors(out))
          + "|pause=" + (c.pause ? "1" : "0"));
    }
  }

  static void registerAll() {
    for (CaseSpec c : CASES) {
      String id = c.id;
      TestFramework.register("Conformance." + id,
          ctx -> checkCase(ctx, id));
    }
  }
}
