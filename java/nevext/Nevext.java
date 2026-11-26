// ----------------------------------------------------------------------------
// Nevext.java —— Nevext 的 Java 实现（Java 11+，单文件，零依赖）。
//
// 行为基准：cpp/nevext/nevext.hpp（C++ 参考实现）。所有错误消息文本、
// 错误恢复语义、行号规则与 C++ 逐字/逐条对齐，由 60 条跨实现通用语料与
// dump 门禁守护（见 docs/zh-cn/test-plan.md）。
//
// 字符串模型：Java 的 String 是 UTF-16 码元序列（char 为 16 位），与 C++ /
// Node.js / C# 同属一个阵营：非 BMP 字符占 2 个码元，代理码点可被表示。
// 本语法的全部结构字符都在 ASCII 区间，因此按 char 扫描与 C++ 的
// u16string 扫描完全等价（见 X2 / D-9）。
//
// API 形状：单文件只有一个顶层 public 类 Nevext，其余类型都是它的静态
// 嵌套类，拷走 Nevext.java 一个文件即可用（与 GDScript / Lua 的 Nevext.Lexer
// 形状一致）。命名按 Java 惯例 PascalCase 类型 / camelCase 成员。
// ----------------------------------------------------------------------------

package nevext;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** Nevext 的 Java 实现入口。 */
public final class Nevext {
  private Nevext() {}

  /** 库版本。与 CHANGELOG.md / git tag 同步，由 tools/check_version.py 守护。 */
  public static final String VERSION = "0.4.0";

  /** 三条错误消息，与 C++ 逐字一致（含句号后的空格）。 */
  public static final String UNCLOSED_MESSAGE = "unclosed string literal. ";
  public static final String INVALID_ESCAPE_MESSAGE = "invalid escape character. ";
  public static final String UNEXPECTED_MESSAGE = "unexpected token. ";

  /** 词法单元类型。ordinal 与 C++ 的 TokenType 枚举逐项对应（0 起）。 */
  public enum TokenType {
    Unexpected,
    EndOfFile,
    RawStr,
    QuotedStr,
    Sep,
  }

  /** 解析结果码。Success 为 0（避开 java.lang 里同名类，语义与 C++ 一致）。 */
  public enum Result {
    Success,
    Error,
  }

  /** 词法单元。literal 为码元原文；EOF / Unexpected 时为空串。 */
  public static final class Token {
    public TokenType type = TokenType.Unexpected;
    public int line = 0;
    public String literal = "";

    public Token() {}

    public Token(TokenType type, int line, String literal) {
      this.type = type;
      this.line = line;
      this.literal = literal;
    }
  }

  /** 一条语句：起始行号 + 展开转义后的字符串列表。 */
  public static final class Statement {
    public final int line;
    public final List<String> strings;

    public Statement(int line, List<String> strings) {
      this.line = line;
      this.strings = strings;
    }
  }

  /** ParseProgram 的返回值。err 取 Result；val 为语句列表。 */
  public static final class ParseResult {
    public final Result err;
    public final List<Statement> val;

    public ParseResult(Result err, List<Statement> val) {
      this.err = err;
      this.val = val;
    }
  }

  /** 转义展开产物。reason 取 unclosed / invalid / 空串；失败时 val 保留已展开前缀。 */
  public static final class EscapeOutcome {
    public final Result err;
    public final String val;
    public final String reason;

    public EscapeOutcome(Result err, String val, String reason) {
      this.err = err;
      this.val = val;
      this.reason = reason;
    }
  }

  /** 转义函数签名。三种内置实现见 nullEscape / nevextEscape / jsonEscape。 */
  @FunctionalInterface
  public interface EscapeFunc {
    EscapeOutcome apply(String src);
  }

  // ---------------------------------------------------------------------------
  // 词法
  // ---------------------------------------------------------------------------

  /** 词法分析器。code 为输入串，pos 为尚未消费部分的起点（char 下标）。 */
  public static final class Lexer {
    public int line = 1;
    public String code = "";
    public final List<String> errors = new ArrayList<>();
    private int pos = 0;

    public Lexer(String code) {
      reset(code);
    }

    /** 复用同一对象解析新输入：行号、游标与错误容器回到初始状态。 */
    public void reset(String code) {
      this.code = code;
      this.pos = 0;
      this.line = 1;
      this.errors.clear();
    }

    /** 取下一 token。输入耗尽后重复调用会一直得到 EndOfFile。 */
    public Token nextToken() {
      skipWs();
      Token token = new Token(TokenType.Unexpected, line, "");
      if (pos >= code.length()) {
        token.type = TokenType.EndOfFile;
      } else if (code.charAt(pos) == ';') {
        token.type = TokenType.Sep;
        token.literal = ";";
        pos += 1;
      } else if (code.charAt(pos) == '"' || code.charAt(pos) == '\'') {
        String literal = scanQuotedString(code.charAt(pos));
        if (literal == null) {
          // 出错只吞掉开头引号，后续 token 仍可继续读出（与 C++ 一致）
          token.type = TokenType.Unexpected;
        } else {
          token.type = TokenType.QuotedStr;
          token.literal = literal;
        }
      } else {
        String literal = scanRawString();
        if (literal == null) {
          // 一个码元都无法推进（撞上终止字符），吞掉 1 个码元避免死循环
          token.type = TokenType.Unexpected;
          pos += 1;
        } else {
          token.type = TokenType.RawStr;
          token.literal = literal;
        }
      }
      return token;
    }

    // --------------------------------------------------------------- 私有

    /** 空白与分隔字符集，与 C++ 的 whiteChars 逐项一致。 */
    private static boolean isWhite(char c) {
      return c == ' ' || c == ',' || c == '\t' || c == '\13' || c == '\f'
          || c == '\n' || c == '\r';
    }

    /** 裸串终止字符中的引号与分号（空白已在 isWhite 里）。 */
    private static boolean isRawStrEnd(char c) {
      return c == ';' || c == '"' || c == '\'';
    }

    /** 引号串扫描：保留转义序列原文，跨行与被转义的换行都推进物理行号。 */
    private String scanQuotedString(char quote) {
      int quotePos = pos;
      pos += 1; // 跳过开头引号
      int start = pos;
      while (pos < code.length()) {
        char c = code.charAt(pos);
        if (c == '\\') {
          pos += 1;
          if (pos >= code.length()) {
            pushError(UNCLOSED_MESSAGE);
            pos = quotePos + 1; // 出错只吞开头引号，与 C++ 一致
            return null;
          }
          if (code.charAt(pos) == '\n') line += 1; // 被转义的换行也计数
          pos += 1;
        } else if (c == quote) {
          String val = code.substring(start, pos);
          pos += 1; // 越过闭合引号
          return val;
        } else {
          if (c == '\n') line += 1; // 引号串可以跨行
          pos += 1;
        }
      }
      pushError(UNCLOSED_MESSAGE);
      pos = quotePos + 1;
      return null;
    }

    /** 裸串扫描：遇到空白、逗号、分号、引号或注释起始符即结束。 */
    private String scanRawString() {
      int start = pos;
      while (pos < code.length()) {
        char c = code.charAt(pos);
        if (isWhite(c) || isRawStrEnd(c)) break;
        if (c == '/' && pos + 1 < code.length()) {
          char next = code.charAt(pos + 1);
          if (next == '/' || next == '*') break;
        }
        pos += 1;
      }
      if (pos == start) return null;
      return code.substring(start, pos);
    }

    /** 跳过空白与两种注释。未闭合的块注释延伸到输入结束，不是错误。 */
    private void skipWs() {
      while (pos < code.length()) {
        char c = code.charAt(pos);
        if (isWhite(c)) {
          if (c == '\n') line += 1;
          pos += 1;
        } else if (startsWith("//")) {
          int nl = code.indexOf('\n', pos + 2);
          if (nl < 0) {
            pos = code.length();
          } else {
            pos = nl + 1;
            line += 1;
          }
        } else if (startsWith("/*")) {
          skipMultilineComment();
        } else {
          break;
        }
      }
    }

    private void skipMultilineComment() {
      pos += 2; // 跳过 /*
      while (pos < code.length()) {
        if (startsWith("*/")) {
          pos += 2;
          break;
        }
        if (code.charAt(pos) == '\n') line += 1;
        pos += 1;
      }
    }

    private boolean startsWith(String form) {
      return code.startsWith(form, pos);
    }

    private void pushError(String msg) {
      errors.add("line " + line + ": " + msg);
    }
  }

  // ---------------------------------------------------------------------------
  // 转义展开
  // ---------------------------------------------------------------------------

  private static final Map<Character, String> NESCAPE_MAP = nevextMap();
  private static final Map<Character, String> JSON_ESCAPE_MAP = jsonMap();

  private static Map<Character, String> nevextMap() {
    Map<Character, String> m = new HashMap<>();
    m.put('\\', "\\");
    m.put('\'', "'");
    m.put('"', "\"");
    m.put('n', "\n");
    m.put('r', "\r");
    m.put('t', "\t");
    m.put('v', "\13");
    m.put('b', "\b");
    m.put('f', "\f");
    return m;
  }

  private static Map<Character, String> jsonMap() {
    Map<Character, String> m = new HashMap<>();
    m.put('"', "\"");
    m.put('\\', "\\");
    m.put('/', "/");
    m.put('b', "\b");
    m.put('f', "\f");
    m.put('n', "\n");
    m.put('r', "\r");
    m.put('t', "\t");
    return m;
  }

  /** 不转义：原样返回（err 恒为 Success）。 */
  public static EscapeOutcome nullEscape(String src) {
    return new EscapeOutcome(Result.Success, src, "");
  }

  /** Nevext 默认转义：classic 九项 + 反斜杠 u 加四位十六进制码点。 */
  public static EscapeOutcome nevextEscape(String src) {
    return escapeWith(src, NESCAPE_MAP, true);
  }

  /** 严格 JSON 转义：不含反斜杠单引号与反斜杠 v，多反斜杠斜杠。 */
  public static EscapeOutcome jsonEscape(String src) {
    return escapeWith(src, JSON_ESCAPE_MAP, true);
  }

  /** 历史入口，与 Parser 默认一致（nevextEscape 的同义词）。 */
  public static EscapeOutcome expandEscapes(String src) {
    return nevextEscape(src);
  }

  private static EscapeOutcome escapeWith(String src, Map<Character, String> map,
                                          boolean jsonUnicode) {
    StringBuilder out = new StringBuilder();
    int i = 0;
    while (i < src.length()) {
      int rel = src.indexOf('\\', i);
      if (rel < 0) {
        out.append(src, i, src.length());
        break;
      }
      out.append(src, i, rel);
      if (rel + 1 >= src.length()) return failed(out, "unclosed");
      char c = src.charAt(rel + 1);
      if (jsonUnicode && c == 'u') {
        if (rel + 6 > src.length()) return failed(out, "invalid");
        int cp = 0;
        for (int k = rel + 2; k < rel + 6; k++) {
          int h = hexValue(src.charAt(k));
          if (h < 0) return failed(out, "invalid");
          cp = cp * 16 + h;
        }
        // 与 C++ 一致：代理码点落成单个 UTF-16 码元（D-9）
        out.append((char) cp);
        i = rel + 6;
        continue;
      }
      String mapped = map.get(c);
      if (mapped == null) return failed(out, "invalid");
      out.append(mapped);
      i = rel + 2;
    }
    return new EscapeOutcome(Result.Success, out.toString(), "");
  }

  private static int hexValue(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
  }

  private static EscapeOutcome failed(StringBuilder partial, String reason) {
    return new EscapeOutcome(Result.Error, partial.toString(), reason);
  }

  // ---------------------------------------------------------------------------
  // 语法
  // ---------------------------------------------------------------------------

  /** 语法分析器。构造时绑定词法器，可用 reset 换绑。 */
  public static final class Parser {
    public final List<String> errors = new ArrayList<>();
    public EscapeFunc escapeFunc;
    private Lexer lexer;
    private Token token = new Token();
    private boolean failed = false;

    public Parser(Lexer lexer) {
      this(lexer, null);
    }

    /** escapeFunc 传 null 时用默认的 nevextEscape。 */
    public Parser(Lexer lexer, EscapeFunc escapeFunc) {
      reset(lexer, escapeFunc);
    }

    /** 重绑词法器并清空错误记录，转义函数保持不变。 */
    public void reset(Lexer lexer) {
      reset(lexer, null);
    }

    /** 重绑词法器并清空错误记录；escapeFunc 非 null 时同时替换转义函数。 */
    public void reset(Lexer lexer, EscapeFunc escapeFunc) {
      this.lexer = lexer;
      if (escapeFunc != null) {
        this.escapeFunc = escapeFunc;
      } else if (this.escapeFunc == null) {
        this.escapeFunc = Nevext::nevextEscape;
      }
      this.errors.clear();
      this.token = new Token();
      this.failed = false;
    }

    /** 解析整个程序，pauseWhenError 默认为 true。 */
    public ParseResult parseProgram() {
      return parseProgram(true);
    }

    /**
     * 解析整个程序。pauseWhenError 为 true 时遇到第一个错误立即停止；
     * 无论哪种模式，出错前已解析的语句都保留在返回值里。
     */
    public ParseResult parseProgram(boolean pauseWhenError) {
      List<Statement> val = new ArrayList<>();
      failed = false;
      for (;;) {
        token = lexer.nextToken();
        if (token.type == TokenType.EndOfFile) {
          // 最后一个语句可以没有 ; 结尾
        } else if (token.type == TokenType.Sep) {
          // 空语句，不处理
        } else if (token.type == TokenType.RawStr
            || token.type == TokenType.QuotedStr) {
          Statement stmt = new Statement(token.line, new ArrayList<>());
          stmt.strings.add(toLiteral(token)); // 先存行号：后续扫描会推进 token
          scanRestOfStatement(stmt);
          val.add(stmt);
        } else {
          // 词法错误（如未闭合字符串）以 Unexpected token 流到这里
          unexpectedTokenError();
        }
        if (token.type == TokenType.EndOfFile) break;
        if (pauseWhenError && !errors.isEmpty()) break;
      }
      return new ParseResult(failed ? Result.Error : Result.Success, val);
    }

    // --------------------------------------------------------------- 私有

    private void scanRestOfStatement(Statement stmt) {
      for (;;) {
        token = lexer.nextToken();
        if (token.type == TokenType.EndOfFile) return;
        if (token.type == TokenType.Unexpected) {
          unexpectedTokenError();
          return;
        }
        if (token.type == TokenType.Sep) return;
        stmt.strings.add(toLiteral(token)); // RawStr / QuotedStr
      }
    }

    /** 只有 QuotedStr 才展开转义；失败保留部分结果并记录错误。 */
    private String toLiteral(Token t) {
      if (t.type != TokenType.QuotedStr) return t.literal;
      EscapeOutcome res = escapeFunc.apply(t.literal);
      if (res.err != Result.Success) {
        String msg = "unclosed".equals(res.reason)
            ? UNCLOSED_MESSAGE : INVALID_ESCAPE_MESSAGE;
        errors.add("line " + t.line + ": " + msg);
        failed = true;
      }
      return res.val;
    }

    private void unexpectedTokenError() {
      errors.add("line " + token.line + ": " + UNEXPECTED_MESSAGE);
      failed = true;
    }
  }
}
