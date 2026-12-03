# CSV 导入变更预检工具

一个使用 MoonBit 开发的命令行工具。项目计划按编号对齐新旧 CSV，预览新增、删除和字段修改，并定位空编号和重复编号。

## 当前进度

命令行入口读取两份 UTF-8 CSV，显示各文件的行数和列数，并检查两份表是否包含指定的编号列。`--key` 默认使用 `id`。

## 本地运行

在项目根目录执行以下命令。项目使用 MoonBit 的 JavaScript 后端，由 Node.js 运行。当前代码使用 MoonBit 工具链 `0.1.20261126` 验证。

```powershell
moon run cmd/main -- --help
moon run cmd/main -- --version
moon run cmd/main -- --key sku examples/products-before.csv examples/products-after.csv
```

示例中，旧表有 2 行数据，新表有 3 行，两份表各有 3 列。`Folders, blue` 是带逗号的单个字段。

CSV 解析使用 [Wayfarer 的 `parse_csv`](https://mooncakes.io/docs/2515050242/wayfarer@0.1.0)，读取文件使用 [`moonbitlang/x/fs`](https://www.moonbitlang.cn/blog/io-support/)。
