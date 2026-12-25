# 最终验收复现说明

《CSV 导入变更预检工具》的参赛版本为 [v0.5.2](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/tree/v0.5.2)。项目把基于旧快照编辑的局部 CSV 补丁合并到当前表，避免意外覆盖其他人对同一字段的改动。

## 先复现名单冲突（只读）

安装 Git、[MoonBit](https://www.moonbitlang.cn/download/) 和 Node.js 24。以下命令在 Windows PowerShell 中验证过。首次运行请从没有同名子目录的位置开始。如果已有参赛版源码，在仓库根目录从 `moon update` 开始。

```powershell
git clone --branch v0.5.2 https://github.com/wh2665840637-ctrl/moonbit-csv-preflight.git
cd moonbit-csv-preflight
moon update
moon build --target js --debug
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/roster-base.csv examples/patch/roster-current.csv examples/patch/roster-update.csv
$LASTEXITCODE
```

**看到 `blocked` 和退出码 `3` 就复现成功了。** 这一步只读三份名单，不生成文件。后面的演示都在仓库根目录运行。

| 编号 | [基线](../examples/patch/roster-base.csv) | [当前表](../examples/patch/roster-current.csv) | [补丁](../examples/patch/roster-update.csv) | 审计判断 |
| --- | --- | --- | --- | --- |
| R001 | A | A | B | `compatible`，可以改为 B |
| R002 | B | D | C | `conflict`，写入 C 会覆盖 D |

[MoonRow 0.1.0](https://mooncakes.io/docs/JingLan0v0/moonrow@0.1.0) 对比基线和补丁，找出两项改动。它的两表对比看不到当前表中的 D。[本项目的三方合并](../cmd/main/patch.mbt) 再读当前值，定位到 R002 的 `group` 字段（补丁第 3 行），因此报告中有 1 个可合并字段（`compatible_cells`），整批预计写入 0 个字段（`would_apply_cells`）。

## 复审后新增工作

[复审提交到参赛版的完整差异](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/d6d4cc08b7e7a41e13d7908c6b9f47dab2f82fb2...v0.5.2) 覆盖以下三项。测试链接固定到参赛版本，便于按行核对。

| 改动 | 实现与测试 | 预期结果 |
| --- | --- | --- |
| [安全保存](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/6f0a1a728a53983edd1911846206c78b0c8eeaba) | [写入源码](../cmd/main/csv_output.mbt) · [文件测试](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/blob/v0.5.2/tests/cli.test.cjs#L326-L371) | 首次保存成功。目标存在时返回 `2` 并保留原文件。冲突时返回 `3`，不生成文件。 |
| [逐字段审计](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/1f0d7c7e253a7a87e8d9799175074afdb13c64a4) | [报告源码](../cmd/main/patch_audit.mbt) · [审计测试](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/blob/v0.5.2/tests/cli.test.cjs#L373-L432) | 报告列出三份文件的行号，冲突时整批预计写入数为零。 |
| [空白列名校验](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/6126640a9c4781e85e64b131beaa5ab90479effb) | [输入源码](../cmd/main/csv_input.mbt) · [列名测试](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/blob/v0.5.2/tests/cli.test.cjs#L43-L61) | 纯空白列名触发退出码 `2`，带文字的列名保留首尾空格。 |

## 测试参赛版

已用 Windows、MoonBit `moonc v1.0.0-rc1+3c0520448` 和 Node.js `24.24.0` 验证。在上方构建完成后运行以下命令。

```powershell
moon check --target js --deny-warn
moon test --target js
moon build --target js --debug
node --test tests/cli.test.cjs
```

预计通过 7 项 MoonBit 单元测试和 24 项命令行测试。

本版显式声明仅支持 JavaScript 后端。[三方合并单元测试](../cmd/main/patch_wbtest.mbt) 直接检查同一行的并发修改能否保留、冲突是否会影响当前表、审计是否区分已应用和缺失编号。[GitHub Actions](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/actions/workflows/verify.yml) 在主分支推送后自动执行检查、构建和测试。

## 商品预检与保存

先运行只读审计。预期状态为 `ready`，`would_apply_cells` 为 `2`。价格和备注对应基线第 2 行、当前表第 3 行、补丁第 2 行。库存没有被编辑，因此不会列入报告。

```powershell
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/products-base.csv --key sku examples/patch/products-current.csv examples/patch/products-update.csv
```

确认报告后再保存。**如果 `merged-products.csv` 已存在，请先换一个新文件名。** 重用已有路径会返回 `2`，原文件保持不变。

```powershell
node _build/js/debug/build/cmd/main/main.js --base examples/patch/products-base.csv --key sku --output merged-products.csv examples/patch/products-current.csv examples/patch/products-update.csv
```

首次保存返回 `0`。打开生成的文件，商品 `001` 的价格应为 `13.00`，备注为空，库存仍为 `27`。当前表新增的商品 `003` 仍在。

## 验证整批拦截

下面两条命令都应返回 `3`。逐条运行，查看各自的 JSON 报告。

```powershell
node _build/js/debug/build/cmd/main/main.js --base examples/patch/roster-base.csv --json examples/patch/roster-current.csv examples/patch/roster-update.csv
node _build/js/debug/build/cmd/main/main.js --base examples/patch/inventory-base.csv --json examples/patch/inventory-current.csv examples/patch/inventory-update.csv
```

- 名单报告中 `R002` 的组别发生冲突，`applied_cells` 为 `0`，`csv` 为 `null`。
- 库存报告中 `WH-01` 已应用，`WH-02` 在当前表缺失，`WH-99` 从未出现在基线。整批拦截。

## 通过 Mooncakes 获取同一版本

[Mooncakes 0.5.2](https://mooncakes.io/docs/wh2665840637-ctrl/moonbit-csv-preflight@0.5.2) 与 Git 标签 `v0.5.2` 对应。使用支持 `moon fetch` 的工具链，在其他 MoonBit 项目之外新建空目录运行以下命令。构建完成后，从顶部名单示例的 `node` 命令开始复现。

```powershell
moon fetch wh2665840637-ctrl/moonbit-csv-preflight@0.5.2
cd .repos/wh2665840637-ctrl/moonbit-csv-preflight/0.5.2
moon build --target js --debug
```

## 贡献与来源

- [MoonRow](https://mooncakes.io/docs/JingLan0v0/moonrow@0.1.0) 负责识别补丁改动。[三方合并](../cmd/main/patch.mbt) 和 [审计报告](../cmd/main/patch_audit.mbt) 负责核对当前表、拦截整批冲突和定位字段。
- 项目使用 [MIT 许可证](../LICENSE)。第三方依赖和 AI 辅助情况见 [README](../README.md#依赖与许可证)。
