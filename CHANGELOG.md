# 更新记录

## v0.6.0 · 两份补丁联合预检

两位编辑可基于同一基线分别提交局部 CSV。新增 `--co-patch`，同一字段相同提议只写一次，分歧报告两份补丁的行号并阻止整批保存。覆盖 81 种单字段组合、互换输入、重排表头、输出保护和缺失编号。[对照演示](README.md#两名编辑各交一份补丁能一起导入吗)

## v0.5.4 · 十二月验收工具链

持续集成固定到 MoonBit 1.0.0-rc3+59b6157b9。README 和验收说明使用同一版本，覆盖 7 项 MoonBit 测试和 26 项命令行测试。保留 v0.5.2 历史快照。

## v0.5.3 · 验收示例与测试

首页并排列出两种审计结果，附上从初审提交到参赛版的差异。该版发布时保留了 `v0.5.2` 参赛快照。

[PR #3](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/pull/3) 增加了两个命令行测试。两个进程把不同补丁写到同一路径时，只有一个能成功，文件内容必须与成功进程的补丁一致。输出目录不存在时，工具应返回 2，且不会把合并内容打印到标准输出。

这两项测试从 v0.5.3 起随包提供，三方合并行为与 v0.5.2 相同。要单独复现，请安装 MoonBit 和 Node.js 24，在仓库根目录执行以下命令。

```powershell
moon update
moon build --target js --debug
node --test --test-name-pattern "two writers|missing output directory" tests/cli.test.cjs
```

去掉 `--test-name-pattern` 及其参数即可运行全部 26 项命令行测试。另有 7 项 MoonBit 测试，通过 `moon test --target js` 运行。

## 已发布版本

| 版本及变更对比 | 日期 | 主要变化 |
| --- | --- | --- |
| [v0.5.2](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/v0.5.1...v0.5.2) | 2026-12-22 | 发布到 [Mooncakes](https://mooncakes.io/docs/wh2665840637-ctrl/moonbit-csv-preflight@0.5.2)，明确只支持 JavaScript 后端，补充三方合并单元测试。 |
| [v0.5.1](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/v0.5.0...v0.5.1) | 2026-12-22 | 拒绝只有空白字符的列名，保留有效列名两端的空格。 |
| [v0.5.0](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/v0.4.1...v0.5.0) | 2026-12-06 | 增加只读的 `--audit`，列出每个字段的处理决定及三份输入的行号。 |
| [v0.4.1](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/v0.4.0...v0.4.1) | 2026-12-05 | 在构建前更新依赖索引，修复无缓存环境的验收流程。 |
| [v0.4.0](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/d6d4cc08b7e7a41e13d7908c6b9f47dab2f82fb2...v0.4.0) | 2026-12-05 | 增加 `--output`，成功时保存新的 UTF-8 文件，拒绝覆盖已有文件。加入自动测试和验收说明。 |

## 更早的开发记录

- [0.3.0](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/d6d4cc08b7e7a41e13d7908c6b9f47dab2f82fb2) 引入[三方合并](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/0724dfdae2103041d96181494dab6fff2f08f333)。MoonRow 识别补丁相对基线的实际改动，本工具与当前表核对，遇到冲突拦截整批。
- [0.2.0](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/3bb18443b5cd89996d27e6c9d0ce02ddcfc8b3ae) 提供两份 CSV 快照对比、删除拦截和 JSON 报告。
