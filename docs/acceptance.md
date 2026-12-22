# 最终验收复现说明

《CSV 导入变更预检工具》的参赛版本为 [v0.5.2](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/tree/v0.5.2)。项目把基于旧快照编辑的局部 CSV 补丁合并到当前表，避免意外覆盖其他人对同一字段的改动。

## 获取项目

[Mooncakes 0.5.2](https://mooncakes.io/docs/wh2665840637-ctrl/moonbit-csv-preflight@0.5.2) 与 Git 标签 `v0.5.2` 对应。运行 `moon view wh2665840637-ctrl/moonbit-csv-preflight@0.5.2` 可以核对模块信息。使用 [README 的 Mooncakes 命令](../README.md#从-mooncakes-试用) 获取源码后，可跳过下方的 `git clone` 和 `cd`，从 `moon update` 开始执行。

## 构建和测试

已使用 Windows、MoonBit `moonc v1.0.0-rc1+3c0520448`、Node.js `24.24.0` 验证。安装 Git、MoonBit 和 Node.js 24 后运行。

```powershell
git clone --branch v0.5.2 https://github.com/wh2665840637-ctrl/moonbit-csv-preflight.git
cd moonbit-csv-preflight
moon update
moon check --target js --deny-warn
moon test --target js
moon build --target js --debug
node --test tests/cli.test.cjs
```

预计通过 7 项 MoonBit 单元测试和 24 项命令行测试。

本版显式声明仅支持 JavaScript 后端。[三方合并单元测试](../cmd/main/patch_wbtest.mbt) 直接检查同一行的并发修改能否保留、冲突是否会影响当前表、审计是否区分已应用和缺失编号。[GitHub Actions](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/actions/workflows/verify.yml) 在主分支推送后自动执行检查、构建和测试。

## v0.5.1 引入的输入校验

旧版会接受只有空白字符的列名，导致审计记录里看不出修改的是哪一列。现在遇到这类输入时，程序会报告文件名和列序号，以退出码 `2` 结束。带有实际文字的列名仍按原文匹配。

以下命令单独运行三项回归测试，覆盖空白列名、列名首尾空格，以及同一行中同时存在可合并、已应用和冲突三个字段的情况。最后一种情况会拦截整批，写入数为零。

```powershell
node --test --test-name-pattern "whitespace-only|surrounding spaces|one row can" tests/cli.test.cjs
```

## 三组演示

输入均为仓库内的虚构示例。以下命令在仓库根目录运行。

```powershell
node _build/js/debug/build/cmd/main/main.js --base examples/patch/products-base.csv --key sku --output merged-products.csv examples/patch/products-current.csv examples/patch/products-update.csv
node _build/js/debug/build/cmd/main/main.js --base examples/patch/roster-base.csv --json examples/patch/roster-current.csv examples/patch/roster-update.csv
node _build/js/debug/build/cmd/main/main.js --base examples/patch/inventory-base.csv --json examples/patch/inventory-current.csv examples/patch/inventory-update.csv
```

| 演示 | 预期结果 | 退出码 |
| --- | --- | --- |
| 商品补丁 | 生成 `merged-products.csv`，商品 `001` 改价至 `13.00` 并清空备注，保留当前库存 `27` 和新商品 `003`。同一输出路径重跑时文件保持原样，命令返回 `2`。 | `0` |
| 名单冲突 | JSON 报告 `R002` 第 3 行，原值 `B`、当前值 `D`、补丁值 `C`。整批拦截，`csv` 为 `null`。 | `3` |
| 库存更新冲突 | `WH-01` 计为已应用，`WH-02` 在当前表缺失，`WH-99` 从未出现在基线。整批拦截。 | `3` |

## 审计演示

```powershell
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/products-base.csv --key sku examples/patch/products-current.csv examples/patch/products-update.csv
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/roster-base.csv examples/patch/roster-current.csv examples/patch/roster-update.csv
```

- 商品报告为 `ready`，`would_apply_cells` 为 `2`。价格和备注定位到基线第 2 行、当前表第 3 行、补丁第 2 行。库存属于未修改字段，清单只展示价格与备注。
- 名单报告为 `blocked`。清单显示 `R001` 可合并，`R002` 的组别有冲突。整批预计写入数为 `0`，退出码为 `3`。

## 贡献与来源

- [MoonRow 0.1.0](https://mooncakes.io/docs/JingLan0v0/moonrow@0.1.0) 用于判断基线和补丁之间实际修改的字段。[三方合并源码](../cmd/main/patch.mbt) 再与当前表核对，决定保留、合并或拦截。
- 初审后增加了 [安全写入](../cmd/main/csv_output.mbt) 和 [保存路径回归测试](../tests/cli.test.cjs)。生成 UTF-8 文件，拒绝覆盖已有路径，整批冲突时省略文件输出。[实现提交](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/6f0a1a728a53983edd1911846206c78b0c8eeaba)
- [逐字段审计](../cmd/main/patch_audit.mbt) 复用同一份合并判断，按三份输入的起始行号定位修改，并区分单个字段可合并与整批可写入。
- 项目使用 [MIT 许可证](../LICENSE)。第三方依赖和 AI 辅助情况见 [README](../README.md#依赖与许可证)。
