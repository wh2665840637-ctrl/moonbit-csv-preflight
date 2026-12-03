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

第一条运行示例按 `sku` 比较商品目录。报告应显示新增 `003`，并显示 `001` 的价格由 `12.00` 改为 `13.00`。含逗号的商品名 `Folders, blue` 仍是一个字段。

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

## 测试

```powershell
moon check --target js --deny-warn
moon build --target js --debug
node --test tests/cli.test.cjs
```

测试覆盖增删改、行列重排、带引号的字段、前导零、UTF-8、源文件行号、异常表头、参数校验及删除规则。

## 依赖与许可证

此仓库包含编号匹配、字段差异、报告和删除规则的 MoonBit 实现，开发和测试使用了 Codex 辅助。CSV 解析复用 [Wayfarer 0.1.0](https://github.com/2515050242/wayfarer)，文件读取使用 [moonbitlang/x 0.5.6](https://github.com/moonbitlang/x)。两项依赖采用 Apache-2.0。本仓库代码采用 [MIT 许可证](LICENSE)。
