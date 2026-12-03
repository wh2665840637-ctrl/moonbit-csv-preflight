# CSV 导入变更预检工具

用 MoonBit 写的本地命令行工具。导入新版 CSV 前，根据编号对齐当前表和待导入表，列出新增、删除、修改及字段的前后值。可以开启禁止删除规则，用于审核全量覆盖导入。

## 运行

安装 [MoonBit 工具链](https://www.moonbitlang.cn/download/) 和 Node.js。在仓库根目录运行以下命令。项目使用 MoonBit 的 JavaScript 后端，已在 Windows 上用 MoonBit `0.1.20261126` 和 Node.js `24.22.3` 验证。

```powershell
moon run cmd/main -- --help
moon run cmd/main -- --version
moon run cmd/main -- --key sku examples/products-before.csv examples/products-after.csv
```

`--key` 指定用于匹配的列，默认是 `id`。两份 CSV 都需要表头且列名集合相同，列顺序和行顺序可以不同。输入须是 UTF-8（允许 BOM），支持 LF、CRLF 及包含逗号和换行的引号字段。编号必须唯一且非空，编号 `001` 和 `1` 是不同记录。比较在内存中完成，保持原始单元格内容和输入文件不变。

| 退出码 | 含义 |
| --- | --- |
| `0` | 报告已生成并且通过所选规则。显示帮助或版本时也返回 `0`。 |
| `2` | 命令参数、文件、编码、CSV 格式、表头或编号有误。 |
| `3` | 使用了 `--forbid-delete` 且发现删除项，已生成报告供检查。 |

## 三组可复现的演示

### 商品价格更新

「运行」一节的商品示例按 `sku` 比较商品目录。报告应显示新增 `003`，并显示 `001` 的价格由 `12.00` 改为 `13.00`。含逗号的商品名 `Folders, blue` 仍是一个字段。

```text
Key: "sku"
Summary: 1 added, 0 removed, 1 modified
ADDED "003"
MODIFIED "001"
  "price": "12.00" -> "13.00"
```

### 库存快照核对

```powershell
moon run cmd/main -- --key sku examples/inventory-before.csv examples/inventory-after.csv
```

新版快照调整了行和列的顺序。报告应只显示 `WH-01` 的 `quantity` 从 `12` 改为 `9`，新增和删除均为零。

### 报名名单覆盖前核对

```powershell
moon run cmd/main -- --forbid-delete examples/registration-before.csv examples/registration-after.csv
```

两份名单使用虚构数据。新表漏掉了 `R002`，报告应显示 `REMOVED "R002"` 和 `BLOCKED`。需要直接获得程序的退出码时，可运行构建后的脚本。此例应返回 `3`。

```powershell
moon build --target js --debug
node _build/js/debug/build/cmd/main/main.js --forbid-delete examples/registration-before.csv examples/registration-after.csv
$LASTEXITCODE
```

## 供脚本读取的 JSON 报告

```powershell
moon run cmd/main -- --json --key sku examples/products-before.csv examples/products-after.csv
```

`--json` 将一份 JSON 报告写到标准输出。其中 `summary` 给出增删改计数，`added` 和 `removed` 列出编号，`modified` 包含各字段变更前后的值。若删除规则拦截，`status` 为 `blocked`，`blocking_rule` 为 `forbid-delete`，报告仍完整输出。无效输入的诊断写到标准错误，退出码为 `2`。

## 从公开仓库复现验收

安装 MoonBit、Node.js 和 Git 后，从一个没有同名目录的位置运行以下命令。`moon test` 检验 MoonBit 比较逻辑，`node --test` 检验构建后的命令行。

```powershell
git clone https://github.com/wh2665840637-ctrl/moonbit-csv-preflight.git
cd moonbit-csv-preflight
moon check --target js --deny-warn
moon test --target js
moon build --target js --debug
node --test tests/cli.test.cjs
```

MoonBit 单元测试直接验证行列对齐、前导零、重复编号的物理行号和表头不一致。命令行测试使用临时目录运行真正的可执行脚本，覆盖参数、编码、多行引号、JSON 报告、退出码及一万条删除记录的完整输出。

## 实现说明

1. [`csv_input.mbt`](cmd/main/csv_input.mbt) 读取原始字节，严格验证 UTF-8，再解析 CSV。这样编码错误会在对比前被发现。
2. [`keyed_csv.mbt`](cmd/main/keyed_csv.mbt) 用指定列建立编号到记录位置的映射。空编号会被拒绝，重复编号会显示两条记录的起始行。编号按原始字符串比较，前导零保留。
3. [`difference.mbt`](cmd/main/difference.mbt) 先按列名对齐两份表，再按编号查找增删改。这里把缺列和多列视为输入错误，避免把表结构变化误报为大量字段修改。
4. [`report.mbt`](cmd/main/report.mbt) 把同一份比对结果输出为文本或 JSON。[`main.mbt`](cmd/main/main.mbt) 负责参数和退出状态。禁止删除规则只影响状态码和报告，程序始终只读取输入文件，具体导入由使用者决定。

## 依赖与许可证

此仓库包含编号匹配、字段差异、报告和删除规则的 MoonBit 实现，开发和测试使用了 Codex 辅助。CSV 解析复用 [Wayfarer 0.1.0](https://github.com/2515050242/wayfarer)，文件读取使用 [moonbitlang/x 0.5.6](https://github.com/moonbitlang/x)。两项依赖采用 Apache-2.0。本仓库代码采用 [MIT 许可证](LICENSE)。
