const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // 库作为模块暴露，测试与 demo 都能 import "nevext"
    const nevext = b.addModule("nevext", .{
        .root_source_file = b.path("nevext/nevext.zig"),
        .target = target,
        .optimize = optimize,
    });

    const test_exe = b.addExecutable(.{
        .name = "nevext_test",
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/test_main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "nevext", .module = nevext }},
        }),
    });
    b.installArtifact(test_exe);

    const run_tests = b.addRunArtifact(test_exe);
    const test_step = b.step("test", "构建并运行测试套件");
    test_step.dependOn(&run_tests.step);

    const demo_exe = b.addExecutable(.{
        .name = "demo01",
        .root_module = b.createModule(.{
            .root_source_file = b.path("demo/demo01.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "nevext", .module = nevext }},
        }),
    });
    b.installArtifact(demo_exe);

    const run_demo = b.addRunArtifact(demo_exe);
    const demo_step = b.step("demo", "构建并运行 demo01");
    demo_step.dependOn(&run_demo.step);
}
