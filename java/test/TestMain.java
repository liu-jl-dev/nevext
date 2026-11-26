// ----------------------------------------------------------------------------
// TestMain.java —— 测试入口。
//
// 用法（与各实现测试入口的约定对齐）：
//   java -cp <classes> TestMain             跑全部用例（Conformance + Impl）
//   java -cp <classes> TestMain Conformance.C0  只跑名字含该子串的用例
//   java -cp <classes> TestMain -v          详细模式（保留参数兼容）
//   java -cp <classes> TestMain --dump      按 C++ 侧同一行格式打印 60 条语料
//                                          的实际结果，用于跨实现 diff 门禁
// ----------------------------------------------------------------------------

public final class TestMain {
  private TestMain() {}

  public static void main(String[] args) {
    TestFramework.useUtf8Stdout();
    TestConformance.registerAll();
    TestImpl.registerAll();

    for (String arg : args) {
      if ("--dump".equals(arg)) {
        TestConformance.dumpConformance();
        return;
      }
    }
    System.exit(TestFramework.runAll(args));
  }
}
