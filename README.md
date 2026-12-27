# CSV 导入变更预检工具

用 MoonBit 写的本地 CSV 导入工具，支持同时预检两份补丁。多人从旧快照导出 CSV、只编辑其中几列时，用三方合并检查是否会覆盖别人已经做过的修改。通过检查后，输出一份可导入的新 CSV。

十二月验收使用 **MoonBit `moonc v1.0.0-rc3+59b6157b9`** 和 Node.js 24。运行 `moon version --all` 检查 `moonc` 行。核心合并算法与 [原参赛快照 v0.5.2](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/tree/v0.5.2) 相同。

**[验收说明与复现命令](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/blob/main/docs/acceptance.md)** · [参赛源码 v0.6.0](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/tree/v0.6.0) · [初审到参赛版的代码差异](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/compare/3bb18443b5cd89996d27e6c9d0ce02ddcfc8b3ae...v0.6.0)

## 两名编辑各交一份补丁，能一起导入吗？

报名处收到了两份从同一份名单导出的修改。甲想把 R001 调到 B 组，把 R002 调到 C 组。乙还要更新 R002 的备注。即使两份补丁各自都能通过预检，一起导入时仍可能互相覆盖。

| 乙对 R002 的提议 | 两份补丁单独检查 | 联合审计 | 整批预计写入 |
| --- | --- | --- | --- |
| [C 组，备注 Reviewed](examples/patch/roster-agree.csv) | 均通过 | `ready`，同值去重 | 3 个字段，退出码 `0` |
| [D 组，备注 Reviewed](examples/patch/roster-disagree.csv) | 均通过 | `blocked`，`patch_disagreement` | 0 个字段，退出码 `3` |

在源码根目录使用 MoonBit 1.0.0-rc3 和 Node.js 24 运行。这里用基线兼作当前名单，让两次实验只改变乙的一个字段。两条审计命令均不写文件。

```powershell
moon update
moon build --target js --debug
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/roster-base.csv --co-patch examples/patch/roster-agree.csv examples/patch/roster-base.csv examples/patch/roster-update.csv
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/roster-base.csv --co-patch examples/patch/roster-disagree.csv examples/patch/roster-base.csv examples/patch/roster-update.csv
```

查看第二份报告中 `decision` 为 `patch_disagreement` 的记录。它指出甲的第 3 行和乙的第 2 行都改了 `R002.group`。甲提议 C，乙提议 D。即使当前表已经等于一方的提议，另一方的不同意见也会阻止整批写入。两份补丁交换位置后，来源行号跟着交换，合并结果一致。

### 保存双方确认的结果

在上面的示例中，确认双方选择 C 后，使用下面的命令保存新文件。重复运行时请换一个新路径。若存在冲突，退出码为 `3`，不生成目标文件。

```powershell
node _build/js/debug/build/cmd/main/main.js --base examples/patch/roster-base.csv --co-patch examples/patch/roster-agree.csv --output approved-roster.csv examples/patch/roster-base.csv examples/patch/roster-update.csv
```

```csv
"id","group","note"
"R001","B","Confirmed"
"R002","C","Reviewed"
```

### 实现边界与依赖分工

- [MoonRow](https://mooncakes.io/docs/JingLan0v0/moonrow@0.1.0) 分别对比每份补丁与其基线投影，找出实际修改。两份输入各自通过此步骤时，仍可能对同一字段提出不同值。
- [三方合并](cmd/main/patch.mbt) 分别核对当前表。[双补丁预检](cmd/main/co_patch.mbt) 按编号和列名归集两份意见，再一次性决定能否写入。同值只计一次，未改的字段不参与竞争。任意冲突都会使 `would_apply_cells` 归零。两份输入都基于同一份当前表判断，避免先后顺序左右结果。
- `--co-patch` 只接受一份额外补丁，必须与 `--base` 一起使用。两份补丁都要包含同一键列，允许编辑不同列。只更新已有记录。沿用下文的单补丁大小限制，处理过程常驻内存。审计到写入之间如有变化，请重新导出当前表再检查。
- `--audit` 中 `first` 是位置参数中的补丁，`second` 来自 `--co-patch`。未提出修改的一方省略对应字段，显式清空保留空字符串。各自与当前表的冲突分别见 `first_conflicts` 和 `second_conflicts`，两人分歧见 `cells`。报告会包含实际值，请只公开虚构样例。
- 保存时加 `--json`，成功沿用单补丁报告，拦截时返回 `audit`、`applied_cells: 0` 和 `csv: null`。无效输入返回 `2`。独立测试见 [81 种字段组合](cmd/main/patch_wbtest.mbt) 和 [命令行回归测试](tests/cli.test.cjs)。


## 同一份补丁，为什么一次放行、一次拦截？

[名单补丁](examples/patch/roster-update.csv) 要把 R001 从 A 组改到 B 组，把 R002 从 B 组改到 C 组。[MoonRow](https://mooncakes.io/docs/JingLan0v0/moonrow@0.1.0) 比较基线和补丁，找出这两处修改。[本工具的三方合并](cmd/main/patch.mbt) 再读取当前名单，判断写入是否会覆盖别人的修改。

| 当前名单 | 审计结果 | 可合并字段数 | 整批预计写入数 | 退出码 |
| --- | --- | --- | --- | --- |
| [两人组别仍为 A、B](examples/patch/roster-base.csv) | `ready` | 2 | 2 | `0` |
| [同事已把 R002 调到 D 组](examples/patch/roster-current.csv) | `blocked` | 1 | 0 | `3` |

第二次审计的 `conflicts[0]` 指向补丁第 3 行的 `R002.group`。写入 C 会覆盖同事刚改的 D，因此整批暂停，R001 也不会写入。退出码 `3` 表示检测到冲突。

安装 MoonBit 1.0.0-rc3 和 Node.js 24 后，在源码根目录运行。以下两条只读命令只换了当前表，均可重复执行。

```powershell
moon build --target js --debug
# 无人改动时，预期 ready，would_apply_cells 为 2
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/roster-base.csv examples/patch/roster-base.csv examples/patch/roster-update.csv
# 同事改动后，预期 blocked，would_apply_cells 为 0
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/roster-base.csv examples/patch/roster-current.csv examples/patch/roster-update.csv
```

## 从 Mooncakes 试用

[Mooncakes 模块](https://mooncakes.io/docs/wh2665840637-ctrl/moonbit-csv-preflight@0.6.0) 提供命令行工具源码、测试和示例。使用支持 `moon fetch` 的 MoonBit 工具链和 Node.js 24，在空目录中运行以下命令。工具使用 JavaScript 后端，直接运行包内的命令行入口即可。

```powershell
moon fetch wh2665840637-ctrl/moonbit-csv-preflight@0.6.0
cd .repos/wh2665840637-ctrl/moonbit-csv-preflight/0.6.0
moon build --target js --debug
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/products-base.csv --key sku examples/patch/products-current.csv examples/patch/products-update.csv
```

预期输出 JSON，含有 `"status":"ready"` 和 `"would_apply_cells":2`。审计仅输出报告，不写文件。也可以按下文的 Git 命令检出相同版本。

## 三方补丁导入

准备三份 UTF-8 CSV。基线是提交者开始编辑前的完整导出，当前表是预检时重新导出的同结构数据，补丁只需包含编号列和要提交的字段。安装 [MoonBit 工具链](https://www.moonbitlang.cn/download/) 和 Node.js 24 后，在仓库根目录运行以下示例。先只读预检，确认状态为 `ready` 后再保存。**如果已有 `merged-products.csv`，请给最后一条命令换个新文件名。** 重用原路径会返回 `2` 并保留原文件。

```powershell
moon update
moon build --target js --debug
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/products-base.csv --key sku examples/patch/products-current.csv examples/patch/products-update.csv
node _build/js/debug/build/cmd/main/main.js --base examples/patch/products-base.csv --key sku --output merged-products.csv examples/patch/products-current.csv examples/patch/products-update.csv
```

工具根据编号和列名对应单元格。无论数据行和表头顺序如何，输出沿用当前表的列名和行列顺序，保留当前表中新加入的记录。

| 单元格状态 | 处理 |
| --- | --- |
| 补丁省略整列，或值与基线相同 | 保留当前值，包括其他人的更新。 |
| 补丁改变值，当前值仍等于基线 | 写入补丁值。字段显式留空且基线非空时，清空该字段。 |
| 补丁改变值，当前值已经等于补丁值 | 视为已应用。重复执行同一补丁可得到同一份 CSV。 |
| 补丁改变值，当前值与基线、补丁均不同 | 记录字段冲突，拦截整批。 |
| 补丁编号不在基线或当前表 | 记录缺失编号，拦截整批。 |

### 三组可复现的补丁示例

1. **商品目录。** 上述命令会把商品 `001` 的价格从 `12.00` 改为 `13.00` 并清空备注，同时保留当前库存 `27` 和新加入的商品 `003`。退出码为 `0`。
2. **报名名单。** 两个人各自把 `R002` 的组别从基线 `B` 改为 `D` 和 `C`。工具报告补丁第 3 行的三个值，拦截整批，包括本可更新的 `R001`。退出码为 `3`。
3. **库存。** `WH-01` 的库存已经更新为补丁中的 `9`，计入已应用。当前表已无 `WH-02`，而 `WH-99` 从未出现在基线，两项都进入冲突报告。退出码为 `3`。

```powershell
node _build/js/debug/build/cmd/main/main.js --json --base examples/patch/roster-base.csv examples/patch/roster-current.csv examples/patch/roster-update.csv
node _build/js/debug/build/cmd/main/main.js --json --base examples/patch/inventory-base.csv examples/patch/inventory-current.csv examples/patch/inventory-update.csv
```

名单示例的输出如下。

```json
{"applied_cells":0,"already_applied_cells":0,"conflicts":[{"code":"concurrent_edit","key":"R002","patch_line":3,"column":"group","base":"B","current":"D","proposed":"C"}],"csv":null}
```

- 默认将成功合并的 CSV 写到标准输出，遇到冲突时将含物理行号的诊断写到标准错误。加 `--json` 后，标准输出为 JSON。被拦截时 `csv` 为 `null` 且 `applied_cells` 为 `0`，`already_applied_cells` 仍报告已经一致的字段数。
- `--output 路径` 将成功合并的 UTF-8 CSV 保存为新文件。目标目录须存在并支持文件硬链接，例如本地 NTFS 或 ext4。目标已存在时返回 `2` 并保留其内容。遇到合并冲突时返回 `3` 并省略文件输出。该选项可与 `--json` 同时使用。
- 基线与当前表需要相同的列名集合，补丁只能更新三份文件中可对应的单条编号记录。表头和编号须唯一且非空。当前表在导出后如果又被修改，重新导出并运行预检。合并在本地内存完成，由使用者按退出码决定是否导入。
- 快照和补丁模式都会拒绝只含空格、制表符等空白字符的列名。其他列名保持原样，`name` 和 ` name ` 是两列。
- 输出的 CSV 使用双引号和 LF。Wayfarer 将引号字段中的换行统一为 LF。提交给 MoonRow 比较的行列子集受其默认限制约束，每份子集最多 50,000 行数据、100 列，每字段最多 262,144 个 UTF-16 单元。

### 与 MoonRow 的关系

[MoonRow 0.1.0](https://mooncakes.io/docs/JingLan0v0/moonrow@0.1.0) 提供两份快照的按键对比，包含行列重排、组合主键、编号诊断以及增删改和 JSON 报告。新版通过依赖调用 `compare_csv`，比较基线和补丁中同一组行列，取得提交者实际修改的字段。

新增的 MoonBit 实现在 [`patch.mbt`](cmd/main/patch.mbt)，负责选择要对比的行列、识别当前数据中的并发冲突、按整批全有或全无规则输出新 CSV。旧版的两份快照命令保留为兼容用法。功能实现见 [三方合并提交](https://github.com/wh2665840637-ctrl/moonbit-csv-preflight/commit/0724dfdae2103041d96181494dab6fff2f08f333)，三组输入和预期输出由 [命令行测试](tests/cli.test.cjs) 校验。

### 导入前审计

用 `--audit` 生成 JSON 清单，供导入前复核。报告只列出补丁相对基线实际改动的字段，以及漏掉或冲突的编号。每条字段记录包含编号、列名、三个值，以及它在基线、当前表和补丁中的起始行号。引号内的换行计入行号。

```powershell
node _build/js/debug/build/cmd/main/main.js --audit --base examples/patch/roster-base.csv examples/patch/roster-current.csv examples/patch/roster-update.csv
```

| 字段或状态 | 含义 |
| --- | --- |
| `status` | `ready` 时整批可合并，退出码为 `0`。 `blocked` 时至少有一项冲突，退出码为 `3`。 |
| `compatible_cells` | 当前值仍等于基线、可以应用补丁的字段数。即使整批被拦截，也保留这个计数供审核。 |
| `would_apply_cells` | 按整批规则实际运行合并时会更新的字段数。整批被拦截时为 `0`。 |
| `already_applied_cells` | 当前值已经等于补丁值的字段数。 |
| `edits[].decision` | `compatible`、`already_applied` 或 `conflict`。缺失编号列在 `conflicts`。 |

在报名名单示例里，`R001` 的组别可以修改，但 `R002` 存在冲突。报告同时展示两项判断，整批的 `would_apply_cells` 为 `0`。审计模式只输出清单，可通过常规合并命令另行生成 CSV。使用 `--audit` 时须提供 `--base`，且不能同时传入 `--output`。

## 两份快照对比

项目使用 MoonBit 的 JavaScript 后端，已在 Windows 上用 MoonBit `0.1.20261126` 和 Node.js `24.24.0` 验证。在仓库根目录运行以下命令。

```powershell
moon run cmd/main -- --help
moon run cmd/main -- --version
moon run cmd/main -- --key sku examples/products-before.csv examples/products-after.csv
```

`--key` 指定用于匹配的列，默认是 `id`。两份 CSV 都需要表头且列名集合相同，列顺序和行顺序可以不同。输入须是 UTF-8（允许 BOM），支持 LF、CRLF 及包含逗号和换行的引号字段。编号必须唯一且非空，编号 `001` 和 `1` 是不同记录。比较在内存中完成，保持原始单元格内容和输入文件不变。

| 退出码 | 含义 |
| --- | --- |
| `0` | 比较或合并成功。显示帮助或版本时也返回 `0`。 |
| `2` | 命令参数、文件读写、编码、CSV 格式、表头或编号有误。 |
| `3` | 三方导入发生冲突，或快照对比开启 `--forbid-delete` 后发现删除项。 |

### 快照对比演示

### 商品价格更新

上一节的商品命令按 `sku` 比较商品目录。报告应显示新增 `003`，并显示 `001` 的价格由 `12.00` 改为 `13.00`。含逗号的商品名 `Folders, blue` 仍是一个字段。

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

### 供脚本读取的快照对比 JSON 报告

```powershell
moon run cmd/main -- --json --key sku examples/products-before.csv examples/products-after.csv
```

`--json` 将一份 JSON 报告写到标准输出。其中 `summary` 给出增删改计数，`added` 和 `removed` 列出编号，`modified` 包含各字段变更前后的值。若删除规则拦截，`status` 为 `blocked`，`blocking_rule` 为 `forbid-delete`，报告仍完整输出。无效输入的诊断写到标准错误，退出码为 `2`。

## 从公开仓库复现验收

以下命令检出十二月验收版 `v0.6.0`。使用 Mooncakes 0.6.0 源码时，从 `moon update` 开始运行。

安装 MoonBit、Node.js 和 Git 后，从一个没有同名目录的位置运行以下命令。`moon test` 检验 MoonBit 比较逻辑，`node --test` 检验构建后的命令行。

```powershell
git clone --branch v0.6.0 https://github.com/wh2665840637-ctrl/moonbit-csv-preflight.git
cd moonbit-csv-preflight
moon update
moon check --target js --deny-warn
moon test --target js
moon build --target js --debug
node --test tests/cli.test.cjs
```

8 项 MoonBit 单元测试直接验证快照比较与三方合并。33 项命令行测试运行构建后的脚本，覆盖三组补丁示例、重复应用、空白列名、数字前导零、多行引号、非法编码、大量删除时的完整报告、UTF-8 保存和同一行内不同字段的合并判断。

## 实现说明

1. [`csv_input.mbt`](cmd/main/csv_input.mbt) 读取原始字节，严格验证 UTF-8，再解析 CSV。这样编码错误会在对比前被发现。
2. [`keyed_csv.mbt`](cmd/main/keyed_csv.mbt) 用指定列建立编号到记录位置的映射。空编号会被拒绝，重复编号会显示两条记录的起始行。编号按原始字符串比较，前导零保留。
3. [`difference.mbt`](cmd/main/difference.mbt) 先按列名对齐两份表，再按编号查找增删改。这里把缺列和多列视为输入错误，避免把表结构变化误报为大量字段修改。
4. [`report.mbt`](cmd/main/report.mbt) 输出快照差异。[`main.mbt`](cmd/main/main.mbt) 负责参数和退出状态。
5. [`patch.mbt`](cmd/main/patch.mbt) 负责补丁冲突判断与合并。[`csv_output.mbt`](cmd/main/csv_output.mbt) 完整写入临时文件后发布到目标路径，拒绝覆盖已有文件。实际导入由使用者执行。
6. [`patch_audit.mbt`](cmd/main/patch_audit.mbt) 把同一套合并判断和输入行号输出为审计报告。

## 依赖与许可证

本仓库代码采用 [MIT 许可证](LICENSE)，开发、测试和仓库说明使用了 Codex 辅助。CSV 解析使用 [Wayfarer 0.1.0](https://github.com/2515050242/wayfarer)，文件读取使用 [moonbitlang/x 0.5.6](https://github.com/moonbitlang/x)，补丁意图识别使用 [MoonRow 0.1.0](https://mooncakes.io/docs/JingLan0v0/moonrow@0.1.0)。三项依赖均采用 Apache-2.0。
