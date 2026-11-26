// ----------------------------------------------------------------------------
// Demo01.java —— Nevext Java 实现的示例程序。
//
// 运行：
//   java -cp <classes> Demo01              解析内置示例
//   java -cp <classes> Demo01 某个文件.txt  解析该文件（UTF-8）
//
// 与 cpp/demo/demo01.cpp 使用同一段内置输入、同一输出格式，因此所有实现的
// demo 输出可以互相 diff，见 docs/zh-cn/test-plan.md 的「demo 门禁」。
//
// 退出码：0 = 解析成功，1 = 有词法/语法错误，2 = 输入文件打不开。
// ----------------------------------------------------------------------------

import java.io.FileDescriptor;
import java.io.FileOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;

import nevext.Nevext;

public final class Demo01 {
  private Demo01() {}

  /** 内置示例：单行注释、裸串与引号串、多行注释、末句省略分号。 */
  static String builtin() {
    String[] parts = {
        "  // 单行注释",
        "  hello \"world\";",
        "  /*            ",
        "  多行注释      ",
        "  */            ",
        "  海上生明月 天涯共此时 // 最后一个语句可以没有分号结尾",
    };
    return String.join("\n", parts);
  }

  /** 无参数时用内置示例；传入文件路径时按 UTF-8 读入，失败返回 null。 */
  static String readInput(String path) {
    try {
      byte[] bytes = Files.readAllBytes(Paths.get(path));
      String text = new String(bytes, StandardCharsets.UTF_8);
      // utf-8-sig 顺带吃掉可能存在的 UTF-8 BOM，与其他实现口径一致
      if (!text.isEmpty() && text.charAt(0) == '\ufeff') text = text.substring(1);
      return text;
    } catch (Exception e) {
      // 与其他实现保持同一句提示文本（走 stderr，不污染 stdout 的解析结果）
      System.err.println("cannot open: " + path);
      return null;
    }
  }

  public static void main(String[] args) {
    // 固定 stdout 为 UTF-8，避免 Windows 默认 GBK 让中文输出与其他实现不一致
    System.setOut(new PrintStream(new FileOutputStream(FileDescriptor.out),
        true, StandardCharsets.UTF_8));

    String src;
    if (args.length == 0) {
      src = builtin();
    } else {
      src = readInput(args[0]);
      if (src == null) System.exit(2);
    }

    Nevext.Lexer lexer = new Nevext.Lexer(src);
    Nevext.Parser parser = new Nevext.Parser(lexer);
    Nevext.ParseResult res = parser.parseProgram(true);

    if (res.err != Nevext.Result.Success) {
      System.out.println("==== Lexer errors =============================");
      for (String e : lexer.errors) System.out.println(e);
      System.out.println("==== Parser errors =============================");
      for (String e : parser.errors) System.out.println(e);
      System.exit(1);
    }

    System.out.println("statements num: " + res.val.size());
    for (int i = 0; i < res.val.size(); i++) {
      Nevext.Statement stmt = res.val.get(i);
      System.out.println("statement " + (i + 1) + " at line " + stmt.line + ":");
      StringBuilder line = new StringBuilder("  ");
      for (String s : stmt.strings) {
        line.append(s).append(' '); // 与 C++ 一致：每个串后跟一个空格
      }
      System.out.println(line.toString());
    }
  }
}
