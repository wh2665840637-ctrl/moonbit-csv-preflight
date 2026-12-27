# 最终验收复现说明

《CSV 导入变更预检工具》的参赛版本为 [v0.6.0](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/tree/v0.6.0)。项目把基于旧快照编辑的局部 CSV 补丁合并到当前表，避免意外覆盖其他人对同一字段的改动。

## 先验证多人合并

用下方命令检出并构建 v0.6.0 后，在仓库根目录运行[双补丁演示](../README.md#两名编辑各交一份补丁能一起导入吗)。两份补丁分别对照基线时都允许写入。将两份补丁放在一起，若双方都提议 C 则共写 3 个字段；若分别提议 C、D，则冲突定位到甲第 3 行和乙第 2 行，整批写入 0 个字段。

独立增量可通过 [v0.5.4 到 v0.6.0 的源码差异](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/v0.5.4...v0.6.0) 和 [合并计划](../cmd/main/co_patch.mbt) 核对。下方的单补丁演示展示另一类风险，即当前表被同事改过。

## 同一份补丁，为什么一次放行、一次拦截？

固定[基线](../examples/patch/roster-base.csv)和[补丁](../examples/patch/roster-update.csv)，只换当前表。补丁要把 R001 从 A 改到 B，把 R002 从 B 改到 C。两次审计均只读，可重复运行。

| 当前表 | R001 组别 | R002 组别 | 状态 | 可合并字段数 `compatible_cells` | 整批预计写入数 `would_apply_cells` | 退出码 |
| --- | --- | --- | --- | --- | --- | --- |
| ① 用基线模拟无人修改 | A | B | `ready` | 2 | 2 | `0` |
| ② [同事已修改 R002](../examples/patch/roster-current.csv) | A | D | `blocked` | 1 | 0 | `3` |

[MoonRow 0.1.0](https://mooncakes.io/docs/JingLan0v0/moonrow@0.1.0) 比较基线和补丁，两次都识别出相同的两处修改。[本工具](../cmd/main/patch.mbt) 再检查当前表，决定整批能否安全导入。[初审提交 `3bb1844` 与参赛版 `v0.6.0` 的完整差异](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/3bb18443b5cd89996d27e6c9d0ce02ddcfc8b3ae...v0.6.0) 中可查看新增的三方合并和审计实现。

本次使用 `moonc v1.0.0-rc3+59b6157b9` 复验。[原始快照 v0.5.2](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/tree/v0.5.2) 保留供比对。[后续变化](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/v0.5.2...v0.6.0) 包括双补丁联合预检、并发保存测试、审计对照示例与工具链更新。

### 检出并构建参赛版

安装 Git、[MoonBit](https://www.moonbitlang.cn/download/) 1.0.0-rc3 和 Node.js 24。以下命令在 Windows PowerShell 中验证过。首次运行请从没有同名子目录的位置开始。如果已有参赛版源码，在仓库根目录从 `moon update` 开始。

```powershell
git clone --branch v0.6.0 https://github.com/wh2665840637-ctrl/moonbit-csv-preflight.git
cd moonbit-csv-preflight
moon version --all
moon update
moon build --target js --debug
```

### 在同一目录依次运行两条命令

两次都以 `--base` 指定基线，最后一个参数始终是补丁。下表列出各命令和 JSON 关键字段，完整报告还包含 `edits` 和 `conflicts`。

| ① 无人改动当前表 | ② 同事已修改 R002 |
| --- | --- |
| `node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/roster-base.csv examples/patch/roster-base.csv examples/patch/roster-update.csv` | `node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/roster-base.csv examples/patch/roster-current.csv examples/patch/roster-update.csv` |
| `{"status":"ready","compatible_cells":2,"would_apply_cells":2}` | `{"status":"blocked","compatible_cells":1,"would_apply_cells":0}` |

在 PowerShell 中，可在每条命令后运行 `$LASTEXITCODE` 核对退出码。

第二次报告的 `conflicts[0]` 指向补丁第 3 行的 `R002.group`。基线为 B，当前为 D，补丁提议 C。直接写入会覆盖 D，因此连可合并的 R001 也暂缓写入。退出码 `3` 表示成功检测到冲突。后续演示继续在仓库根目录运行。

## 复审后新增工作

[复审提交到参赛版的完整差异](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/d6d4cc08b7e7a41e13d7908c6b9f47dab2f82fb2...v0.6.0) 下表列出其中三项，双补丁验证见页首。测试链接固定到参赛版本，便于按行核对。

| 改动 | 实现与测试 | 预期结果 |
| --- | --- | --- |
| [安全保存](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/6f0a1a728a53983edd1911846206c78b0c8eeaba) | [写入源码](../cmd/main/csv_output.mbt) · [文件测试](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/blob/v0.6.0/tests/cli.test.cjs#L326-L371) | 首次保存成功。目标存在时返回 `2` 并保留原文件。冲突时返回 `3`，不生成文件。 |
| [逐字段审计](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/1f0d7c7e253a7a87e8d9799175074afdb13c64a4) | [报告源码](../cmd/main/patch_audit.mbt) · [审计测试](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/blob/v0.6.0/tests/cli.test.cjs#L373-L432) | 报告列出三份文件的行号，冲突时整批预计写入数为零。 |
| [空白列名校验](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/6126640a9c4781e85e64b131beaa5ab90479effb) | [输入源码](../cmd/main/csv_input.mbt) · [列名测试](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/blob/v0.6.0/tests/cli.test.cjs#L43-L61) | 纯空白列名触发退出码 `2`，带文字的列名保留首尾空格。 |

## 测试参赛版

已用 Windows、MoonBit `moonc v1.0.0-rc3+59b6157b9` 和 Node.js `24.24.0` 验证。在上方构建完成后运行以下命令。

```powershell
moon check --target js --deny-warn
moon test --target js
moon build --target js --debug
node --test tests/cli.test.cjs
```

预计通过 8 项 MoonBit 单元测试和 33 项命令行测试。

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

[Mooncakes 0.6.0](https://mooncakes.io/docs/wh2665840637-ctrl/moonbit-csv-preflight@0.6.0) 与 Git 标签 `v0.6.0` 对应。使用支持 `moon fetch` 的工具链，在其他 MoonBit 项目之外新建空目录运行以下命令。构建完成后，从顶部对照表的两条 `node` 命令开始复现。

```powershell
moon fetch wh2665840637-ctrl/moonbit-csv-preflight@0.6.0
cd .repos/wh2665840637-ctrl/moonbit-csv-preflight/0.6.0
moon build --target js --debug
```

## 贡献与来源

- [MoonRow](https://mooncakes.io/docs/JingLan0v0/moonrow@0.1.0) 负责识别补丁改动。[三方合并](../cmd/main/patch.mbt) 和 [审计报告](../cmd/main/patch_audit.mbt) 负责核对当前表、拦截整批冲突和定位字段。
- 项目使用 [MIT 许可证](../LICENSE)。第三方依赖和 AI 辅助情况见 [README](../README.md#依赖与许可证)。
