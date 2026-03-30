#!/bin/bash

# file-renamer.sh - 批量文件重命名工具
# 支持前缀、后缀、序号批量重命名，文件类型过滤，预览，备份与撤销功能

set -e

# 版本信息
VERSION="1.0.0"
SCRIPT_NAME="file-renamer"

# 默认配置
DRY_RUN=false
VERBOSE=false
SILENT=false
BACKUP_DIR=".file-renamer-backup"
BACKUP_TIMESTAMP=""

# 重命名模式
MODE=""
PREFIX=""
SUFFIX=""
START_NUM=1
NUM_WIDTH=0
EXTENSION=""

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 日志函数
log_info() {
    if [[ "$SILENT" == false ]]; then
        echo -e "${BLUE}[INFO]${NC} $1"
    fi
}

log_success() {
    if [[ "$SILENT" == false ]]; then
        echo -e "${GREEN}[SUCCESS]${NC} $1"
    fi
}

log_warning() {
    if [[ "$SILENT" == false ]]; then
        echo -e "${YELLOW}[WARNING]${NC} $1"
    fi
}

log_error() {
    if [[ "$SILENT" == false ]]; then
        echo -e "${RED}[ERROR]${NC} $1" >&2
    fi
}

log_verbose() {
    if [[ "$VERBOSE" == true ]]; then
        echo -e "${BLUE}[VERBOSE]${NC} $1"
    fi
}

# 显示帮助信息
show_help() {
    cat << EOF
批量文件重命名工具 v${VERSION}

用法: $SCRIPT_NAME [选项] <目录路径>

选项:
    -h, --help              显示帮助信息
    -v, --version           显示版本信息
    -p, --prefix <前缀>     添加前缀
    -s, --suffix <后缀>     添加后缀
    -n, --number [起始数字] 添加序号（默认从1开始）
    -w, --width <宽度>      序号宽度（如3表示001,002）
    -e, --ext <扩展名>      只处理指定扩展名的文件（如txt,jpg,png）
    -d, --dry-run           预览模式，只显示将要执行的操作
    -b, --backup            创建备份（默认启用）
    -u, --undo              撤销上一次操作
    --verbose               详细日志模式
    --silent                静默模式（只输出错误）

示例:
    # 给所有txt文件添加前缀"doc_"
    $SCRIPT_NAME -p "doc_" -e txt /path/to/files

    # 给所有文件添加序号（001, 002, 003...）
    $SCRIPT_NAME -n 1 -w 3 /path/to/files

    # 预览重命名操作（不实际执行）
    $SCRIPT_NAME -p "test_" -d /path/to/files

    # 撤销上一次操作
    $SCRIPT_NAME -u /path/to/files

    # 组合使用：给jpg文件添加前缀和序号
    $SCRIPT_NAME -p "img_" -n 1 -w 3 -e jpg /path/to/files
EOF
}

# 显示版本信息
show_version() {
    echo "$SCRIPT_NAME version $VERSION"
}

# 解析命令行参数
parse_args() {
    local args=()

    while [[ $# -gt 0 ]]; do
        case $1 in
            -h|--help)
                show_help
                exit 0
                ;;
            -v|--version)
                show_version
                exit 0
                ;;
            -p|--prefix)
                PREFIX="$2"
                MODE="prefix"
                shift 2
                ;;
            -s|--suffix)
                SUFFIX="$2"
                MODE="suffix"
                shift 2
                ;;
            -n|--number)
                if [[ -n "$2" && "$2" != -* ]]; then
                    START_NUM="$2"
                    shift 2
                else
                    START_NUM=1
                    shift
                fi
                MODE="number"
                ;;
            -w|--width)
                NUM_WIDTH="$2"
                shift 2
                ;;
            -e|--ext)
                EXTENSION="$2"
                shift 2
                ;;
            -d|--dry-run)
                DRY_RUN=true
                shift
                ;;
            -b|--backup)
                # 备份默认启用，此选项用于显式启用
                shift
                ;;
            -u|--undo)
                MODE="undo"
                shift
                ;;
            --verbose)
                VERBOSE=true
                shift
                ;;
            --silent)
                SILENT=true
                shift
                ;;
            -*)
                log_error "未知选项: $1"
                show_help
                exit 1
                ;;
            *)
                args+=("$1")
                shift
                ;;
        esac
    done

    # 检查目录参数
    if [[ ${#args[@]} -eq 0 && "$MODE" != "undo" ]]; then
        log_error "请指定目标目录"
        show_help
        exit 1
    fi

    if [[ ${#args[@]} -gt 0 ]]; then
        TARGET_DIR="${args[0]}"
    fi
}

# 验证目录
validate_directory() {
    local dir="$1"
    if [[ ! -d "$dir" ]]; then
        log_error "目录不存在: $dir"
        exit 1
    fi

    if [[ ! -r "$dir" ]]; then
        log_error "没有权限读取目录: $dir"
        exit 1
    fi

    # 转换为绝对路径
    TARGET_DIR="$(cd "$dir" && pwd)"
}

# 获取文件扩展名
get_extension() {
    local filename="$1"
    if [[ "$filename" =~ \. ]]; then
        echo "${filename##*.}"
    else
        echo ""
    fi
}

# 获取文件名（不含扩展名）
get_basename() {
    local filename="$1"
    if [[ "$filename" =~ \. ]]; then
        echo "${filename%.*}"
    else
        echo "$filename"
    fi
}

# 检查文件扩展名是否匹配
match_extension() {
    local filename="$1"
    local allowed_exts="$2"

    if [[ -z "$allowed_exts" ]]; then
        return 0
    fi

    local file_ext
    file_ext=$(get_extension "$filename")

    # 支持逗号分隔的多个扩展名
    IFS=',' read -ra EXTS <<< "$allowed_exts"
    for ext in "${EXTS[@]}"; do
        # 去除空格
        ext=$(echo "$ext" | tr -d ' ')
        # 去除可能的点号前缀
        ext="${ext#\.}"
        if [[ "$(echo "$file_ext" | tr '[:upper:]' '[:lower:]')" == "$(echo "$ext" | tr '[:upper:]' '[:lower:]')" ]]; then
            return 0
        fi
    done

    return 1
}

# 生成备份目录路径
get_backup_dir() {
    echo "${TARGET_DIR}/${BACKUP_DIR}"
}

# 生成备份时间戳
get_backup_timestamp() {
    date +"%Y%m%d_%H%M%S"
}

# 创建备份
create_backup() {
    local backup_dir
    backup_dir=$(get_backup_dir)
    BACKUP_TIMESTAMP=$(get_backup_timestamp)
    local timestamp_dir="${backup_dir}/${BACKUP_TIMESTAMP}"

    if [[ "$DRY_RUN" == true ]]; then
        log_verbose "[预览] 将创建备份目录: $timestamp_dir"
        return 0
    fi

    if [[ ! -d "$backup_dir" ]]; then
        mkdir -p "$backup_dir"
        log_verbose "创建备份根目录: $backup_dir"
    fi

    mkdir -p "$timestamp_dir"

    # 创建备份记录文件
    local record_file="${timestamp_dir}/.backup_record"
    echo "BACKUP_TIME=$(date)" > "$record_file"
    echo "TARGET_DIR=$TARGET_DIR" >> "$record_file"

    echo "$timestamp_dir"
}

# 备份单个文件
backup_file() {
    local src="$1"
    local backup_timestamp_dir="$2"
    local filename
    filename=$(basename "$src")

    if [[ "$DRY_RUN" == true ]]; then
        log_verbose "[预览] 备份文件: $filename"
        return 0
    fi

    cp "$src" "${backup_timestamp_dir}/"
    log_verbose "已备份: $filename"
}

# 撤销操作
undo_last_operation() {
    local backup_dir
    backup_dir=$(get_backup_dir)

    if [[ ! -d "$backup_dir" ]]; then
        log_error "没有找到备份目录，无法撤销"
        exit 1
    fi

    # 获取最新的备份
    local latest_backup
    latest_backup=$(ls -1t "$backup_dir" 2>/dev/null | grep -E '^[0-9]{8}_[0-9]{6}$' | head -1)

    if [[ -z "$latest_backup" ]]; then
        log_error "没有找到可撤销的备份"
        exit 1
    fi

    local backup_path="${backup_dir}/${latest_backup}"

    log_info "准备撤销操作，恢复备份: $latest_backup"

    if [[ "$DRY_RUN" == true ]]; then
        log_info "[预览] 将从备份恢复以下文件:"
        for file in "$backup_path"/*; do
            if [[ -f "$file" && "$(basename "$file")" != ".backup_record" ]]; then
                echo "  恢复: $(basename "$file")"
            fi
        done
        return 0
    fi

    # 读取备份记录
    local record_file="${backup_path}/.backup_record"
    local original_dir
    if [[ -f "$record_file" ]]; then
        original_dir=$(grep "^TARGET_DIR=" "$record_file" | cut -d'=' -f2)
    else
        original_dir="$TARGET_DIR"
    fi

    # 恢复文件
    local restored_count=0
    for file in "$backup_path"/*; do
        if [[ -f "$file" && "$(basename "$file")" != ".backup_record" ]]; then
            local filename
            filename=$(basename "$file")
            cp "$file" "${original_dir}/"
            ((restored_count++))
            log_verbose "已恢复: $filename"
        fi
    done

    # 删除备份目录
    rm -rf "$backup_path"

    log_success "撤销完成，已恢复 $restored_count 个文件"
}

# 格式化序号
format_number() {
    local num="$1"
    local width="$2"

    if [[ "$width" -gt 0 ]]; then
        printf "%0${width}d" "$num"
    else
        echo "$num"
    fi
}

# 生成新文件名
generate_new_name() {
    local old_name="$1"
    local num="$2"
    local base_name
    local extension

    base_name=$(get_basename "$old_name")
    extension=$(get_extension "$old_name")

    local new_name=""

    case "$MODE" in
        prefix)
            new_name="${PREFIX}${base_name}"
            ;;
        suffix)
            new_name="${base_name}${SUFFIX}"
            ;;
        number)
            local formatted_num
            formatted_num=$(format_number "$num" "$NUM_WIDTH")
            new_name="${formatted_num}_${base_name}"
            ;;
        *)
            # 组合模式
            new_name="${base_name}"
            if [[ -n "$PREFIX" ]]; then
                new_name="${PREFIX}${new_name}"
            fi
            if [[ -n "$SUFFIX" ]]; then
                new_name="${new_name}${SUFFIX}"
            fi
            if [[ "$MODE" == *"number"* || -n "$START_NUM" && "$START_NUM" != "1" ]]; then
                local formatted_num
                formatted_num=$(format_number "$num" "$NUM_WIDTH")
                new_name="${formatted_num}_${new_name}"
            fi
            ;;
    esac

    # 添加扩展名
    if [[ -n "$extension" ]]; then
        new_name="${new_name}.${extension}"
    fi

    echo "$new_name"
}

# 检查文件名是否已存在
check_duplicate() {
    local dir="$1"
    local new_name="$2"

    if [[ -e "${dir}/${new_name}" ]]; then
        return 1
    fi
    return 0
}

# 执行重命名
perform_rename() {
    local src="$1"
    local dest="$2"

    if [[ "$DRY_RUN" == true ]]; then
        return 0
    fi

    mv "$src" "$dest"
}

# 主重命名逻辑
rename_files() {
    local dir="$1"
    local count=0
    local skipped=0
    local current_num="$START_NUM"

    # 创建备份
    local backup_timestamp_dir
    backup_timestamp_dir=$(create_backup)

    log_info "开始处理目录: $dir"
    log_verbose "模式: ${MODE:-组合}, 前缀: '$PREFIX', 后缀: '$SUFFIX', 起始序号: $START_NUM"

    if [[ "$DRY_RUN" == true ]]; then
        log_info "========== 预览模式 =========="
    fi

    # 收集文件列表
    local files=()
    while IFS= read -r -d '' file; do
        files+=("$file")
    done < <(find "$dir" -maxdepth 1 -type f -print0 2>/dev/null | sort -z)

    if [[ ${#files[@]} -eq 0 ]]; then
        log_warning "目录中没有文件"
        return 0
    fi

    log_verbose "找到 ${#files[@]} 个文件"

    # 处理每个文件
    for file in "${files[@]}"; do
        local filename
        filename=$(basename "$file")

        # 跳过备份目录中的文件
        if [[ "$filename" == ".file-renamer-backup" || "$filename" == "$BACKUP_DIR" ]]; then
            continue
        fi

        # 跳过脚本自身
        if [[ "$filename" == "$(basename "$0")" ]]; then
            continue
        fi

        # 检查扩展名过滤
        if ! match_extension "$filename" "$EXTENSION"; then
            log_verbose "跳过（扩展名不匹配）: $filename"
            continue
        fi

        # 生成新文件名
        local new_name
        new_name=$(generate_new_name "$filename" "$current_num")

        # 检查是否重名
        if [[ "$new_name" == "$filename" ]]; then
            log_verbose "跳过（名称未改变）: $filename"
            ((skipped++))
            continue
        fi

        if ! check_duplicate "$dir" "$new_name"; then
            log_warning "跳过（目标文件已存在）: $filename -> $new_name"
            ((skipped++))
            continue
        fi

        # 显示操作
        if [[ "$SILENT" == false ]]; then
            if [[ "$DRY_RUN" == true ]]; then
                echo "[预览] $filename -> $new_name"
            else
                echo "$filename -> $new_name"
            fi
        fi

        # 备份原文件
        backup_file "$file" "$backup_timestamp_dir"

        # 执行重命名
        perform_rename "$file" "${dir}/${new_name}"

        ((count++))
        ((current_num++))
    done

    if [[ "$DRY_RUN" == true ]]; then
        log_info "========== 预览结束 =========="
        log_info "将重命名 $count 个文件，跳过 $skipped 个文件"
        log_info "使用 --dry-run 预览，未执行实际操作"
    else
        log_success "重命名完成: $count 个文件已重命名，$skipped 个文件被跳过"

        # 保存操作记录
        if [[ -n "$backup_timestamp_dir" && -d "$backup_timestamp_dir" && $count -gt 0 ]]; then
            local record_file="${backup_timestamp_dir}/.backup_record"
            echo "RENAME_COUNT=$count" >> "$record_file"
            echo "MODE=$MODE" >> "$record_file"
            echo "PREFIX=$PREFIX" >> "$record_file"
            echo "SUFFIX=$SUFFIX" >> "$record_file"
            log_info "备份已保存，如需撤销请运行: $SCRIPT_NAME -u '$dir'"
        elif [[ $count -eq 0 && -d "$backup_timestamp_dir" ]]; then
            # 如果没有文件被重命名，删除空备份
            rm -rf "$backup_timestamp_dir"
        fi
    fi
}

# 主函数
main() {
    parse_args "$@"

    # 处理撤销操作
    if [[ "$MODE" == "undo" ]]; then
        if [[ -z "$TARGET_DIR" ]]; then
            log_error "请指定要撤销操作的目录"
            exit 1
        fi
        validate_directory "$TARGET_DIR"
        undo_last_operation
        exit 0
    fi

    # 验证目录
    validate_directory "$TARGET_DIR"

    # 检查是否有重命名操作
    if [[ -z "$MODE" && -z "$PREFIX" && -z "$SUFFIX" ]]; then
        log_error "请指定至少一个重命名操作（-p, -s, -n）"
        show_help
        exit 1
    fi

    # 执行重命名
    rename_files "$TARGET_DIR"
}

# 运行主函数
main "$@"
