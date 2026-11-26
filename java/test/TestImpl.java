// ----------------------------------------------------------------------------
// TestImpl.java —— Java 实现私有的用例。
//
// 通用语料（TestConformance.java）各实现共用；本文件放 Java 自己关心的
// 工程性用例：对象复用、终止性、长裸串、大输入，以及一条 UTF-16 码元模型
// 用例（JV-05，对应 X2 / D-9）。
// ----------------------------------------------------------------------------

import java.util.List;

import nevext.Nevext;

final class TestImpl {
  /** JV-01 Lexer.reset / Parser.reset 能让实例重用到另一份源码。 */
  static void resetAreReusable(Context ctx) {
    Nevext.Lexer lexer = new Nevext.Lexer("a b");
    Nevext.Parser parser = new Nevext.Parser(lexer);
    Nevext.ParseResult first = parser.parseProgram(true);
    TestFramework.checkEq(ctx, 1, first.val.size(), "第一次语句数");
    TestFramework.checkEq(ctx, "Success", first.err.name(), "第一次返回值");

    lexer.reset("c; d");
    parser.reset(lexer);
    Nevext.ParseResult second = parser.parseProgram(true);
    TestFramework.checkEq(ctx, 2, second.val.size(), "第二次语句数");
    if (second.val.size() >= 2) {
      TestFramework.checkEq(ctx, "c", second.val.get(0).strings.get(0), "第 1 条语句");
      TestFramework.checkEq(ctx, "d", second.val.get(1).strings.get(0), "第 2 条语句");
    }
    TestFramework.checkEq(ctx, 0, parser.errors.size(), "Parser 错误数（reset 应清空）");
    TestFramework.checkEq(ctx, 0, lexer.errors.size(), "Lexer 错误数（reset 应清空）");
    TestFramework.checkEq(ctx, 1, lexer.line, "行号应回到 1");
  }

  /** JV-02 终止性：病态串的每个前缀都要能在阈值内扫到 EOF，不死循环。 */
  static void pathologicalInputsTerminate(Context ctx) {
    String src = "a \"b\\c' /* xx //\ny ;\t'z\"*/ ;";
    for (int i = 0; i <= src.length(); i++) {
      Nevext.Lexer lexer = new Nevext.Lexer(src.substring(0, i));
      boolean reachedEof = false;
      for (int n = 0; n < 200; n++) {
        if (lexer.nextToken().type == Nevext.TokenType.EndOfFile) {
          reachedEof = true;
          break;
        }
      }
      TestFramework.checkTrue(ctx, reachedEof, "前缀[" + i + "]能在阈值内扫到 EOF");
    }
  }

  /** JV-03 长裸串不被截断。 */
  static void longRawTokenIsComplete(Context ctx) {
    StringBuilder b = new StringBuilder();
    for (int i = 0; i < 1000; i++) b.append('x');
    b.append(';');
    Nevext.Token token = new Nevext.Lexer(b.toString()).nextToken();
    TestFramework.checkEq(ctx, "RawStr", token.type.name(), "token 类型");
    TestFramework.checkEq(ctx, 1000, token.literal.length(), "裸串长度");
  }

  /** JV-04 大量语句全部解析（游标实现不应有性能悬崖）。 */
  static void manyStatementsAreAllParsed(Context ctx) {
    StringBuilder b = new StringBuilder();
    for (int i = 0; i < 500; i++) b.append("s").append(i).append(" a b;\n");
    Nevext.Parser parser = new Nevext.Parser(new Nevext.Lexer(b.toString()));
    Nevext.ParseResult res = parser.parseProgram(true);
    TestFramework.checkEq(ctx, 500, res.val.size(), "语句数");
    TestFramework.checkEq(ctx, "Success", res.err.name(), "返回值");
    TestFramework.checkEq(ctx, "s0", res.val.get(0).strings.get(0), "首语句首串");
    TestFramework.checkEq(ctx, "s499", res.val.get(499).strings.get(0), "末语句首串");
    TestFramework.checkEq(ctx, 500, res.val.get(499).line, "末语句行号");
  }

  /** JV-05 Java 的 String 是 UTF-16 码元序列：非 BMP 字符占 2 个 char。 */
  static void surrogatePairCodeUnits(Context ctx) {
    String emoji = "\uD83D\uDE00";
    TestFramework.checkEq(ctx, 2, emoji.length(), "emoji 的 UTF-16 码元数");
    Nevext.Lexer lexer = new Nevext.Lexer("\"" + emoji + "\"");
    Nevext.Token token = lexer.nextToken();
    TestFramework.checkEq(ctx, "QuotedStr", token.type.name(), "token 类型");
    TestFramework.checkEq(ctx, 2, token.literal.length(), "token literal 码元数");
    TestFramework.checkEq(ctx, emoji, token.literal, "token literal 内容");

    // 码点转义落成单个 UTF-16 码元，与 C++ / JS / C# 一致（D-9）
    Nevext.EscapeOutcome res = Nevext.expandEscapes("\\u4e2d");
    TestFramework.checkEq(ctx, 1, res.val.length(), "码点转义的码元数");
    TestFramework.checkEq(ctx, "\u4e2d", res.val, "码点转义内容");
  }

  /** JV-06 注入 nullEscape 后引号串不再展开转义。 */
  static void injectEscapeIsHonored(Context ctx) {
    Nevext.Lexer lexer = new Nevext.Lexer("\"a\\nb\"");
    Nevext.Parser parser = new Nevext.Parser(lexer, Nevext::nullEscape);
    Nevext.ParseResult res = parser.parseProgram(true);
    TestFramework.checkEq(ctx, "Success", res.err.name(), "返回值");
    TestFramework.checkEq(ctx, 1, res.val.size(), "语句数");
    if (!res.val.isEmpty()) {
      List<String> strings = res.val.get(0).strings;
      TestFramework.checkEq(ctx, 1, strings.size(), "字符串数");
      TestFramework.checkEq(ctx, "a\\nb", strings.get(0), "转义未展开");
    }
    TestFramework.checkEq(ctx, 0, parser.errors.size(), "错误数");
  }

  static void registerAll() {
    TestFramework.register("Impl.ResetAreReusable", TestImpl::resetAreReusable);
    TestFramework.register("Impl.PathologicalInputsTerminate",
        TestImpl::pathologicalInputsTerminate);
    TestFramework.register("Impl.LongRawTokenIsComplete",
        TestImpl::longRawTokenIsComplete);
    TestFramework.register("Impl.ManyStatementsAreAllParsed",
        TestImpl::manyStatementsAreAllParsed);
    TestFramework.register("Impl.SurrogatePairCodeUnits",
        TestImpl::surrogatePairCodeUnits);
    TestFramework.register("Impl.InjectEscapeIsHonored",
        TestImpl::injectEscapeIsHonored);
  }
}
