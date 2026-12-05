# 最终验收复现说明

《CSV 导入变更预检工具》的参赛版本为 [v0.4.1](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/tree/v0.4.1)。项目把基于旧快照编辑的局部 CSV 补丁合并到当前表，避免意外覆盖其他人对同一字段的改动。

## 构建和测试

已使用 Windows、MoonBit `moonc v1.0.0-rc1+3c0520448`、Node.js `24.22.3` 验证。安装 Git、MoonBit 和 Node.js 24 后运行。

```powershell
git clone --branch v0.4.1 https://github.com/wh2665840637-ctrl/moonbit-csv-preflight.git
cd moonbit-csv-preflight
moon update
moon check --target js --deny-warn
moon test --target js
moon build --target js --debug
node --test tests/cli.test.cjs
```

预计通过 4 项 MoonBit 单元测试和 18 项命令行测试。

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

## 贡献与来源

- [MoonRow 0.1.0](https://mooncakes.io/docs/JingLan0v0/moonrow@0.1.0) 用于判断基线和补丁之间实际修改的字段。[三方合并源码](../cmd/main/patch.mbt) 再与当前表核对，决定保留、合并或拦截。
- 初审后增加了 [安全写入](../cmd/main/csv_output.mbt) 和 [保存路径回归测试](../tests/cli.test.cjs)。生成 UTF-8 文件，拒绝覆盖已有路径，整批冲突时省略文件输出。[实现提交](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/6f0a1a728a53983edd1911846206c78b0c8eeaba)
- 项目使用 [MIT 许可证](../LICENSE)。第三方依赖和 AI 辅助情况见 [README](../README.md#依赖与许可证)。
