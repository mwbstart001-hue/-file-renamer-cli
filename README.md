# file-renamer-cli

**批量文件重命名命令行工具**

基于纯 Shell/Bash 脚本实现，不依赖第三方程序，支持 Linux / Mac 直接运行。

---

## ✨ 核心特性

| 功能 | 描述 |
|------|------|
| 📝 **参数解析** | 支持长/短命令行参数，使用体验友好 |
| 🔄 **前缀/后缀** | 批量为文件添加前缀或后缀 |
| 🔢 **序号编号** | 支持自定义宽度和起始值的序号重命名 |
| 🔍 **类型过滤** | 按文件扩展名过滤，支持多类型 |
| 👁️ **预览模式** | 操作前预览效果，不实际修改文件 |
| 💾 **自动备份** | 操作前自动备份源文件，安全可靠 |
| ↩️ **一键撤销** | 支持撤销上次重命名操作 |
| 🤫 **静默模式** | 无输出模式，适合脚本自动化调用 |
| 📋 **详细日志** | 输出详细操作日志，便于排查问题 |

---

## 🚀 快速开始

### 安装

只需下载脚本并赋予执行权限即可使用：

```bash
# 赋予执行权限
chmod +x file-renamer-cli

# （可选）添加到系统PATH，方便全局调用
sudo ln -s $(realpath file-renamer-cli) /usr/local/bin/
```

### 基础使用

```bash
# 查看帮助
./file-renamer-cli --help

# 查看版本
./file-renamer-cli --version
```

---

## 📖 使用示例

### 1. 添加前缀

为所有 jpg 和 png 文件添加前缀 "vacation_"：

```bash
./file-renamer-cli -p "vacation_" -e jpg -e png
```

**效果：**
- `photo1.jpg` → `vacation_photo1.jpg`
- `nature.png` → `vacation_nature.png`

### 2. 添加后缀

为所有 txt 文件添加后缀 "\_edited"：

```bash
./file-renamer-cli -s "_edited" -e txt
```

**效果：**
- `notes.txt` → `notes_edited.txt`
- `report.txt` → `report_edited.txt`

### 3. 序号重命名

使用两位序号重命名所有文件，从 01 开始：

```bash
./file-renamer-cli -n -w 2
```

**效果：**
- `fileA.jpg` → `01.jpg`
- `fileB.txt` → `02.txt`

### 4. 组合使用（前缀 + 序号）

添加前缀 "img_" 并使用三位序号，从 100 开始：

```bash
./file-renamer-cli -p "img_" -n -w 3 -t 100
```

**效果：**
- `old1.jpg` → `img_old1_100.jpg`
- `old2.jpg` → `img_old2_101.jpg`

### 5. 预览模式

使用 `--preview` 参数预览操作效果，不实际修改文件：

```bash
./file-renamer-cli -p "test_" -e jpg --preview
```

### 6. 静默模式

无任何输出（适合脚本自动化）：

```bash
./file-renamer-cli -p "batch_" -q
```

### 7. 详细日志模式

输出详细操作日志：

```bash
./file-renamer-cli -p "debug_" -v
```

### 8. 撤销操作

一键撤销上次重命名操作：

```bash
./file-renamer-cli --undo
```

---

## ⚙️ 完整选项说明

| 选项 | 长选项 | 描述 | 默认值 |
|------|--------|------|--------|
| `-p` | `--prefix` | 添加前缀（如：`-p "vacation_"`） | - |
| `-s` | `--suffix` | 添加后缀（不含扩展名，如：`-s "_final"`） | - |
| `-n` | `--numbering` | 启用序号编号 | 关闭 |
| `-w` | `--width` | 序号宽度（数字位数） | `3` |
| `-t` | `--start` | 序号起始值 | `1` |
| `-e` | `--ext` | 指定文件扩展名（可多次使用） | 所有文件 |
| | `--preview` | 预览模式（不实际执行） | 关闭 |
| | `--no-backup` | 不创建备份文件 | 创建备份 |
| | `--undo` | 撤销上次操作 | - |
| `-q` | `--quiet` | 静默模式（无输出） | 关闭 |
| `-v` | `--verbose` | 详细日志模式 | 关闭 |
| `-h` | `--help` | 显示帮助信息 | - |
| | `--version` | 显示版本信息 | - |

---

## 📂 文件备份位置

备份文件默认存储在：

```bash
~/.file-renamer-backups/
```

每次操作会生成一个时间戳命名的备份目录，如：`backup_20240115_143022/`

---

## 🔒 安全特性

1. **自动备份**：默认开启，操作前自动备份所有涉及文件
2. **冲突检测**：自动检测目标文件是否存在，避免覆盖
3. **无变化跳过**：如果文件名无变化则跳过该文件
4. **可撤销**：支持一键撤销功能

---

## 🛠️ 高级用法

### 在脚本中使用

```bash
#!/bin/bash
# 自动化重命名脚本示例

LOG_FILE="./rename.log"

# 使用静默模式批量重命名
./file-renamer-cli -p "batch_$(date +%Y%m%d)_" -q

if [ $? -eq 0 ]; then
    echo "[$(date)] 重命名成功" >> "$LOG_FILE"
else
    echo "[$(date)] 重命名失败" >> "$LOG_FILE"
fi
```

### 配合 find 使用

```bash
# 批量处理子目录中的文件
find ./photos -type d -exec sh -c 'cd "$1" && /path/to/file-renamer-cli -p "album_" -e jpg' _ {} \;
```

---

## 📝 注意事项

1. 脚本默认只处理**当前目录**下的文件，不递归子目录
2. 脚本自身文件会被自动排除（不会重命名自己）
3. 序号重命名时，文件按名称排序后编号
4. 建议重要文件操作前先使用 `--preview` 确认效果

---

## 🐛 问题排查

如果遇到问题，可以启用详细日志模式获取更多信息：

```bash
./file-renamer-cli -p "test_" -v
```

日志文件同时会被写入 `~/.file-renamer-backups/rename_*.log`

---

## 📄 许可证

MIT License - 可自由使用和修改。