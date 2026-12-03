# CSV 导入变更预检工具

一个使用 MoonBit 开发的命令行工具。项目计划按编号对齐新旧 CSV，预览新增、删除和字段修改，并定位空编号和重复编号。

## 当前进度

命令行入口已支持 `--help` 和 `--version`。接下来实现 CSV 读取和按编号比较。

## 本地运行

在项目根目录执行以下命令。项目使用 MoonBit 的 JavaScript 后端，由 Node.js 运行。当前代码使用 MoonBit 工具链 `0.1.20261126` 验证。

```powershell
moon run cmd/main -- --help
moon run cmd/main -- --version
```
