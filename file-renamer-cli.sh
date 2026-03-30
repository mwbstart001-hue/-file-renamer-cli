#!/bin/bash

set -e

VERSION="1.0.0"
SCRIPT_NAME="file-renamer-cli"
BACKUP_DIR="$HOME/.file-renamer-backups"
LOG_FILE=""

VERBOSE=false
SILENT=false
DRY_RUN=false
PREFIX=""
SUFFIX=""
START_NUM=1
NUM_WIDTH=3
FILE_EXT=""
TARGET_DIR="."
UNDO_MODE=false

log_info() {
    if [ "$SILENT" = false ]; then
        echo "[INFO] $1"
    fi
    if [ -n "$LOG_FILE" ]; then
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] [INFO] $1" >> "$LOG_FILE"
    fi
}

log_verbose() {
    if [ "$VERBOSE" = true ] && [ "$SILENT" = false ]; then
        echo "[DEBUG] $1"
    fi
    if [ -n "$LOG_FILE" ]; then
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] [DEBUG] $1" >> "$LOG_FILE"
    fi
}

log_error() {
    echo "[ERROR] $1" >&2
    if [ -n "$LOG_FILE" ]; then
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] [ERROR] $1" >> "$LOG_FILE"
    fi
}

log_success() {
    if [ "$SILENT" = false ]; then
        echo "[SUCCESS] $1"
    fi
    if [ -n "$LOG_FILE" ]; then
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] [SUCCESS] $1" >> "$LOG_FILE"
    fi
}

show_help() {
    cat << EOF
$SCRIPT_NAME v$VERSION - 批量文件重命名工具

用法:
    $SCRIPT_NAME [选项] <目录>

核心选项:
    -p, --prefix <前缀>      添加文件名前缀
    -s, --suffix <后缀>      添加文件名后缀（扩展名前）
    -n, --number             添加序号前缀
    --start <数字>           序号起始值（默认: 1）
    --width <数字>           序号位数（默认: 3，如 001, 002...）
    -e, --ext <扩展名>       只处理指定扩展名的文件（如: jpg,png,txt）

操作选项:
    --preview                预览模式，只显示将要执行的操作
    --undo                   撤销最近一次重命名操作
    --list-backups           列出所有备份记录

输出选项:
    -v, --verbose            详细日志模式
    -q, --quiet              静默模式，只输出错误信息
    -l, --log <文件>         日志输出到指定文件

其他选项:
    -h, --help               显示帮助信息
    --version                显示版本信息

示例:
    # 为所有 jpg 文件添加前缀 "vacation_"
    $SCRIPT_NAME -p "vacation_" -e jpg ./photos

    # 为所有文件添加序号前缀和后缀
    $SCRIPT_NAME -n -s "_backup" ./data

    # 预览重命名操作
    $SCRIPT_NAME --preview -p "test_" ./files

    # 撤销最近一次操作
    $SCRIPT_NAME --undo

    # 列出备份记录
    $SCRIPT_NAME --list-backups

EOF
}

show_version() {
    echo "$SCRIPT_NAME v$VERSION"
}

init_backup_dir() {
    if [ ! -d "$BACKUP_DIR" ]; then
        mkdir -p "$BACKUP_DIR"
        log_verbose "创建备份目录: $BACKUP_DIR"
    fi
}

create_backup() {
    local timestamp=$(date '+%Y%m%d_%H%M%S')
    local backup_file="$BACKUP_DIR/backup_${timestamp}.txt"
    echo "# Backup created at $(date)" > "$backup_file"
    echo "# Directory: $TARGET_DIR" >> "$backup_file"
    echo "# Operation: $OPERATION_DESC" >> "$backup_file"
    echo "---" >> "$backup_file"
    echo "$backup_file"
}

list_backups() {
    init_backup_dir
    echo "备份记录列表:"
    echo "=================="
    local count=0
    local backups=$(ls "$BACKUP_DIR"/backup_*.txt 2>/dev/null || true)
    for backup in $backups; do
        if [ -f "$backup" ]; then
            count=$((count + 1))
            local timestamp=$(basename "$backup" | sed 's/backup_\([0-9_]*\)\.txt/\1/')
            local formatted_time=$(echo "$timestamp" | sed 's/\([0-9]\{4\}\)\([0-9]\{2\}\)\([0-9]\{2\}\)_\([0-9]\{2\}\)\([0-9]\{2\}\)\([0-9]\{2\}\)/\1-\2-\3 \4:\5:\6/')
            echo "[$count] $formatted_time - $(basename "$backup")"
        fi
    done
    if [ $count -eq 0 ]; then
        echo "暂无备份记录"
    fi
}

get_latest_backup() {
    local latest=""
    local backups=$(ls -t "$BACKUP_DIR"/backup_*.txt 2>/dev/null || true)
    for backup in $backups; do
        if [ -f "$backup" ]; then
            latest="$backup"
            break
        fi
    done
    echo "$latest"
}

undo_last_operation() {
    init_backup_dir
    local backup_file=$(get_latest_backup)
    
    if [ -z "$backup_file" ] || [ ! -f "$backup_file" ]; then
        log_error "没有找到可撤销的备份记录"
        exit 1
    fi
    
    log_info "正在撤销操作: $(basename "$backup_file")"
    
    local success_count=0
    local fail_count=0
    
    while IFS= read -r line; do
        if [[ "$line" == *" => "* ]]; then
            local new_name=$(echo "$line" | sed 's/ => .*//')
            local old_name=$(echo "$line" | sed 's/.* => //')
            
            if [ -f "$new_name" ]; then
                if mv "$new_name" "$old_name" 2>/dev/null; then
                    log_verbose "恢复: $new_name -> $old_name"
                    success_count=$((success_count + 1))
                else
                    log_error "恢复失败: $new_name"
                    fail_count=$((fail_count + 1))
                fi
            else
                log_verbose "跳过（文件不存在）: $new_name"
            fi
        fi
    done < "$backup_file"
    
    rm -f "$backup_file"
    log_success "撤销完成: 成功 $success_count 个，失败 $fail_count 个"
}

generate_new_name() {
    local old_name="$1"
    local base_name=$(basename "$old_name")
    local dir_name=$(dirname "$old_name")
    local name_part="${base_name%.*}"
    local ext_part="${base_name##*.}"
    
    if [ "$base_name" = "$name_part" ]; then
        ext_part=""
    else
        ext_part=".$ext_part"
    fi
    
    local new_name=""
    
    if [ -n "$PREFIX" ]; then
        new_name="${PREFIX}${name_part}"
    else
        new_name="${name_part}"
    fi
    
    if [ -n "$SUFFIX" ]; then
        new_name="${new_name}${SUFFIX}"
    fi
    
    new_name="${new_name}${ext_part}"
    
    if [ "$NUMBER_MODE" = true ]; then
        local num_str=$(printf "%0${NUM_WIDTH}d" "$CURRENT_NUM")
        new_name="${num_str}_${new_name}"
        CURRENT_NUM=$((CURRENT_NUM + 1))
    fi
    
    echo "${dir_name}/${new_name}"
}

get_files_to_rename() {
    local files=()
    
    if [ -n "$FILE_EXT" ]; then
        IFS=',' read -ra EXT_ARRAY <<< "$FILE_EXT"
        for ext in "${EXT_ARRAY[@]}"; do
            ext=$(echo "$ext" | tr -d ' ')
            while IFS= read -r -d '' file; do
                files+=("$file")
            done < <(find "$TARGET_DIR" -maxdepth 1 -type f -iname "*.${ext}" -print0 2>/dev/null)
        done
    else
        while IFS= read -r -d '' file; do
            files+=("$file")
        done < <(find "$TARGET_DIR" -maxdepth 1 -type f -print0 2>/dev/null)
    fi
    
    printf '%s\n' "${files[@]}" | sort
}

validate_params() {
    if [ -z "$PREFIX" ] && [ -z "$SUFFIX" ] && [ "$NUMBER_MODE" = false ] && [ "$UNDO_MODE" = false ] && [ "$LIST_BACKUPS" = false ]; then
        log_error "请指定至少一个重命名操作: -p (前缀), -s (后缀), -n (序号)"
        echo "使用 --help 查看帮助信息"
        exit 1
    fi
    
    if [ ! -d "$TARGET_DIR" ]; then
        log_error "目标目录不存在: $TARGET_DIR"
        exit 1
    fi
}

parse_args() {
    NUMBER_MODE=false
    LIST_BACKUPS=false
    
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -p|--prefix)
                PREFIX="$2"
                shift 2
                ;;
            -s|--suffix)
                SUFFIX="$2"
                shift 2
                ;;
            -n|--number)
                NUMBER_MODE=true
                shift
                ;;
            --start)
                START_NUM="$2"
                shift 2
                ;;
            --width)
                NUM_WIDTH="$2"
                shift 2
                ;;
            -e|--ext)
                FILE_EXT="$2"
                shift 2
                ;;
            --preview)
                DRY_RUN=true
                shift
                ;;
            --undo)
                UNDO_MODE=true
                shift
                ;;
            --list-backups)
                LIST_BACKUPS=true
                shift
                ;;
            -v|--verbose)
                VERBOSE=true
                shift
                ;;
            -q|--quiet)
                SILENT=true
                shift
                ;;
            -l|--log)
                LOG_FILE="$2"
                shift 2
                ;;
            -h|--help)
                show_help
                exit 0
                ;;
            --version)
                show_version
                exit 0
                ;;
            -*)
                log_error "未知选项: $1"
                echo "使用 --help 查看帮助信息"
                exit 1
                ;;
            *)
                TARGET_DIR="$1"
                shift
                ;;
        esac
    done
}

main() {
    parse_args "$@"
    
    if [ "$VERBOSE" = true ] && [ "$SILENT" = true ]; then
        log_error "不能同时使用详细模式和静默模式"
        exit 1
    fi
    
    if [ "$LIST_BACKUPS" = true ]; then
        list_backups
        exit 0
    fi
    
    if [ "$UNDO_MODE" = true ]; then
        undo_last_operation
        exit 0
    fi
    
    validate_params
    
    CURRENT_NUM=$START_NUM
    OPERATION_DESC=""
    [ -n "$PREFIX" ] && OPERATION_DESC="${OPERATION_DESC}前缀:${PREFIX} "
    [ -n "$SUFFIX" ] && OPERATION_DESC="${OPERATION_DESC}后缀:${SUFFIX} "
    [ "$NUMBER_MODE" = true ] && OPERATION_DESC="${OPERATION_DESC}序号:起始${START_NUM} "
    [ -n "$FILE_EXT" ] && OPERATION_DESC="${OPERATION_DESC}类型:${FILE_EXT} "
    
    log_info "目标目录: $TARGET_DIR"
    log_info "操作: $OPERATION_DESC"
    
    local files=()
    while IFS= read -r file; do
        [ -n "$file" ] && files+=("$file")
    done < <(get_files_to_rename)
    
    if [ ${#files[@]} -eq 0 ]; then
        log_info "没有找到匹配的文件"
        exit 0
    fi
    
    log_info "找到 ${#files[@]} 个文件待处理"
    
    if [ "$DRY_RUN" = true ]; then
        echo ""
        echo "===== 预览模式 ====="
        echo "以下是将要执行的重命名操作:"
        echo ""
    fi
    
    init_backup_dir
    local backup_file=""
    [ "$DRY_RUN" = false ] && backup_file=$(create_backup)
    
    local success_count=0
    local skip_count=0
    local fail_count=0
    
    for file in "${files[@]}"; do
        local new_file=$(generate_new_name "$file")
        
        if [ "$file" = "$new_file" ]; then
            log_verbose "跳过（无变化）: $(basename "$file")"
            skip_count=$((skip_count + 1))
            continue
        fi
        
        if [ -f "$new_file" ] && [ "$DRY_RUN" = false ]; then
            log_error "文件已存在，跳过: $new_file"
            skip_count=$((skip_count + 1))
            continue
        fi
        
        if [ "$DRY_RUN" = true ]; then
            echo "  $(basename "$file") => $(basename "$new_file")"
        else
            if mv "$file" "$new_file" 2>/dev/null; then
                echo "$new_file => $file" >> "$backup_file"
                log_verbose "重命名: $(basename "$file") => $(basename "$new_file")"
                success_count=$((success_count + 1))
            else
                log_error "重命名失败: $(basename "$file")"
                fail_count=$((fail_count + 1))
            fi
        fi
    done
    
    if [ "$DRY_RUN" = true ]; then
        echo ""
        echo "===== 预览完成 ====="
        log_info "共 ${#files[@]} 个文件将被处理"
    else
        echo ""
        log_success "重命名完成!"
        echo "  成功: $success_count"
        echo "  跳过: $skip_count"
        echo "  失败: $fail_count"
        [ -n "$backup_file" ] && log_info "备份已保存: $backup_file"
        log_info "可使用 --undo 撤销此操作"
    fi
}

main "$@"
