# Android Log Plugin for Oh-My-Zsh
# 提供便捷的 Android 日志查看和管理功能

# 列出所有已安装的包名
# 用法: aloglist [搜索关键字]
aloglist() {
    local search=$1
    
    if [ -z "$search" ]; then
        echo "列出所有已安装的应用包名:"
        adb shell pm list packages | sed 's/package://' | sort
    else
        echo "包含 '$search' 的应用:"
        adb shell pm list packages | grep -i "$search" | sed 's/package://' | sort
    fi
}

# 列出正在运行的包名
# 用法: alogps [搜索关键字]
alogps() {
    local search=$1
    
    if [ -z "$search" ]; then
        echo "正在运行的应用进程:"
        adb shell ps | grep -E "^[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+"
    else
        echo "包含 '$search' 的运行进程:"
        adb shell ps | grep -i "$search"
    fi
}

# 查看指定包名的日志（支持模糊匹配）
# 用法: alogcat com.example.app 或 alogcat example
alogcat() {
    if [ -z "$1" ]; then
        echo "用法: alogcat <包名或关键字> [可选:保存文件路径]"
        echo "示例: alogcat com.example.app"
        echo "示例: alogcat example        # 模糊匹配"
        echo "示例: alogcat com.example.app ~/logs/app.log"
        echo ""
        echo "提示: 使用 'aloglist <关键字>' 搜索包名"
        return 1
    fi
    
    local keyword=$1
    local logfile=$2
    local package=""
    
    # 检查是否是完整包名格式 (至少包含一个点)
    if [[ "$keyword" == *.* ]]; then
        package=$keyword
    else
        # 模糊搜索包名
        echo "搜索包含 '$keyword' 的应用..."
        local packages=($(adb shell pm list packages | grep -i "$keyword" | sed 's/package://' | sort))
        
        if [ ${#packages[@]} -eq 0 ]; then
            echo "❌ 未找到包含 '$keyword' 的应用"
            echo "提示: 使用 'aloglist' 查看所有包名"
            return 1
        elif [ ${#packages[@]} -eq 1 ]; then
            package=${packages[1]}
            echo "✓ 找到应用: $package"
        else
            echo "找到 ${#packages[@]} 个匹配的应用:"
            local i=1
            for pkg in "${packages[@]}"; do
                echo "  $i) $pkg"
                ((i++))
            done
            echo ""
            read "choice?请选择 [1-${#packages[@]}]: "
            
            if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le ${#packages[@]} ]; then
                package=${packages[$choice]}
                echo "✓ 已选择: $package"
            else
                echo "❌ 无效选择"
                return 1
            fi
        fi
    fi
    
    # 尝试获取进程 PID，如果存在则使用 PID 过滤（更精确）
    local pid=$(adb shell pidof "$package" 2>/dev/null | awk '{print $1}')
    
    if [ -n "$pid" ]; then
        echo "✓ 找到进程 PID: $pid"
        # 使用 PID 过滤（和 Android Studio 一样）
        if [ -n "$logfile" ]; then
            echo "正在监控 $package (PID: $pid) 的日志，保存到: $logfile"
            echo "按 Ctrl+C 停止..."
            adb logcat -v color --pid=$pid | tee "$logfile"
        else
            echo "正在监控 $package (PID: $pid) 的日志..."
            echo "按 Ctrl+C 停止..."
            adb logcat -v color --pid=$pid
        fi
    else
        echo "⚠ 应用未在运行，使用包名过滤模式（可能不完整）"
        echo "提示: 先启动应用以获得完整日志"
        # 降级到包名过滤
        if [ -n "$logfile" ]; then
            echo "正在监控包含 '$package' 的日志，保存到: $logfile"
            echo "按 Ctrl+C 停止..."
            adb logcat -v color | grep --line-buffered -i "$package" | tee "$logfile"
        else
            echo "正在监控包含 '$package' 的日志..."
            echo "按 Ctrl+C 停止..."
            adb logcat -v color | grep --line-buffered -i "$package"
        fi
    fi
}

# 查看指定包名的日志并自动保存到文件（支持模糊匹配）
# 用法: alogcat-save com.example.app
alogcat-save() {
    if [ -z "$1" ]; then
        echo "用法: alogcat-save <包名或关键字> [可选:保存目录]"
        echo "示例: alogcat-save com.example.app"
        echo "示例: alogcat-save example        # 模糊匹配"
        echo "示例: alogcat-save com.example.app ~/logs/"
        return 1
    fi
    
    local keyword=$1
    local log_dir=${2:-"$HOME/android-logs"}
    local package=""
    
    # 检查是否是完整包名格式
    if [[ "$keyword" == *.* ]]; then
        package=$keyword
    else
        # 模糊搜索包名
        echo "搜索包含 '$keyword' 的应用..."
        local packages=($(adb shell pm list packages | grep -i "$keyword" | sed 's/package://' | sort))
        
        if [ ${#packages[@]} -eq 0 ]; then
            echo "❌ 未找到包含 '$keyword' 的应用"
            return 1
        elif [ ${#packages[@]} -eq 1 ]; then
            package=${packages[1]}
            echo "✓ 找到应用: $package"
        else
            echo "找到 ${#packages[@]} 个匹配的应用:"
            local i=1
            for pkg in "${packages[@]}"; do
                echo "  $i) $pkg"
                ((i++))
            done
            echo ""
            read "choice?请选择 [1-${#packages[@]}]: "
            
            if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le ${#packages[@]} ]; then
                package=${packages[$choice]}
                echo "✓ 已选择: $package"
            else
                echo "❌ 无效选择"
                return 1
            fi
        fi
    fi
    
    # 创建日志目录
    mkdir -p "$log_dir"
    
    # 生成带时间戳的日志文件名
    local timestamp=$(date +"%Y%m%d_%H%M%S")
    local package_name=$(echo "$package" | sed 's/\./_/g')
    local logfile="$log_dir/${package_name}_${timestamp}.log"
    
    # 尝试获取进程 PID
    local pid=$(adb shell pidof "$package" 2>/dev/null | awk '{print $1}')
    
    if [ -n "$pid" ]; then
        echo "✓ 找到进程 PID: $pid"
        echo "正在监控 $package (PID: $pid) 的日志"
        echo "日志保存到: $logfile"
        echo "按 Ctrl+C 停止..."
        adb logcat -v color --pid=$pid | tee "$logfile"
    else
        echo "⚠ 应用未在运行，使用包名过滤模式"
        echo "正在监控 $package 的日志"
        echo "日志保存到: $logfile"
        echo "按 Ctrl+C 停止..."
        adb logcat -v color | grep --line-buffered -i "$package" | tee "$logfile"
    fi
}

# 清除 logcat 缓冲区
# 用法: alogclear
alogclear() {
    echo "清除 logcat 缓冲区..."
    adb logcat -c
    echo "完成!"
}

# 查看指定级别的日志
# 用法: aloglevel E (Error), W (Warning), I (Info), D (Debug), V (Verbose)
aloglevel() {
    if [ -z "$1" ]; then
        echo "用法: aloglevel <级别> [包名]"
        echo "级别: E (Error), W (Warning), I (Info), D (Debug), V (Verbose)"
        echo "示例: aloglevel E"
        echo "示例: aloglevel E com.example.app"
        return 1
    fi
    
    local level=$1
    local package=$2
    
    if [ -n "$package" ]; then
        echo "监控 $package 的 $level 级别日志..."
        adb logcat -v color *:$level | grep --line-buffered -i "$package"
    else
        echo "监控所有 $level 级别日志..."
        adb logcat -v color *:$level
    fi
}

# 查看崩溃日志
# 用法: alogcrash [包名]
alogcrash() {
    local package=$1
    
    if [ -n "$package" ]; then
        echo "查看 $package 的崩溃日志..."
        adb logcat -d | grep -E "FATAL|AndroidRuntime" | grep -i "$package"
    else
        echo "查看所有崩溃日志..."
        adb logcat -d | grep -E "FATAL|AndroidRuntime"
    fi
}

# 实时查看指定 TAG 的日志
# 用法: alogtag MainActivity
alogtag() {
    if [ -z "$1" ]; then
        echo "用法: alogtag <TAG名称> [可选:保存文件]"
        echo "示例: alogtag MainActivity"
        echo "示例: alogtag MainActivity ~/logs/tag.log"
        return 1
    fi
    
    local tag=$1
    local logfile=$2
    
    if [ -n "$logfile" ]; then
        echo "监控 TAG: $tag 的日志，保存到: $logfile"
        adb logcat -v color -s "$tag" | tee "$logfile"
    else
        echo "监控 TAG: $tag 的日志..."
        adb logcat -v color -s "$tag"
    fi
}

# 导出当前所有日志到文件
# 用法: alogdump [文件路径]
alogdump() {
    local log_dir=${1:-"$HOME/android-logs"}
    mkdir -p "$log_dir"
    
    local timestamp=$(date +"%Y%m%d_%H%M%S")
    local logfile="$log_dir/logcat_dump_${timestamp}.log"
    
    echo "导出日志到: $logfile"
    adb logcat -d > "$logfile"
    echo "完成! 日志文件大小: $(du -h "$logfile" | cut -f1)"
}

# 查看指定包的进程 ID
# 用法: alogpid com.example.app
alogpid() {
    if [ -z "$1" ]; then
        echo "用法: alogpid <包名>"
        return 1
    fi
    
    local package=$1
    echo "查找 $package 的进程信息..."
    adb shell ps | grep -i "$package"
}

# 持续监控包名日志，按 PID 过滤（更精确，支持模糊匹配）
# 用法: alogcat-pid com.example.app
alogcat-pid() {
    if [ -z "$1" ]; then
        echo "用法: alogcat-pid <包名或关键字> [可选:保存文件]"
        echo "提示: 使用 'aloglist <关键字>' 搜索包名"
        return 1
    fi
    
    local keyword=$1
    local logfile=$2
    local package=""
    
    # 检查是否是完整包名格式
    if [[ "$keyword" == *.* ]]; then
        package=$keyword
    else
        # 模糊搜索包名
        echo "搜索包含 '$keyword' 的应用..."
        local packages=($(adb shell pm list packages | grep -i "$keyword" | sed 's/package://' | sort))
        
        if [ ${#packages[@]} -eq 0 ]; then
            echo "❌ 未找到包含 '$keyword' 的应用"
            return 1
        elif [ ${#packages[@]} -eq 1 ]; then
            package=${packages[1]}
            echo "✓ 找到应用: $package"
        else
            echo "找到 ${#packages[@]} 个匹配的应用:"
            local i=1
            for pkg in "${packages[@]}"; do
                echo "  $i) $pkg"
                ((i++))
            done
            echo ""
            read "choice?请选择 [1-${#packages[@]}]: "
            
            if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le ${#packages[@]} ]; then
                package=${packages[$choice]}
                echo "✓ 已选择: $package"
            else
                echo "❌ 无效选择"
                return 1
            fi
        fi
    fi
    
    # 获取进程 PID
    local pid=$(adb shell ps | grep "$package" | awk '{print $2}' | head -n 1)
    
    if [ -z "$pid" ]; then
        echo "错误: 未找到包 $package 的运行进程"
        return 1
    fi
    
    echo "找到进程 PID: $pid"
    
    if [ -n "$logfile" ]; then
        echo "监控 PID $pid ($package) 的日志，保存到: $logfile"
        adb logcat -v color --pid=$pid | tee "$logfile"
    else
        echo "监控 PID $pid ($package) 的日志..."
        adb logcat -v color --pid=$pid
    fi
}

# 别名定义
alias alog='adb logcat -v color'
alias alogc='adb logcat -c'
alias aloge='adb logcat -v color *:E'  # 只显示错误
alias alogw='adb logcat -v color *:W'  # 只显示警告及以上
alias alogi='adb logcat -v color *:I'  # 只显示信息及以上

# 显示帮助信息
alog-help() {
    cat << 'EOF'
Android Log Plugin - 使用帮助
============================

基本命令:
  alog                    - 查看所有日志
  alogc / alogclear      - 清除日志缓冲区
  aloge                  - 只显示 Error 级别日志
  alogw                  - 只显示 Warning 及以上级别日志
  alogi                  - 只显示 Info 及以上级别日志

包名查询:
  aloglist [关键字]      - 列出所有已安装的应用包名（可搜索）
  alogps [关键字]        - 列出正在运行的应用进程（可搜索）

包名相关（支持模糊匹配）:
  alogcat <包名/关键字> [文件]      - 查看指定包的日志，支持模糊匹配
  alogcat-save <包名/关键字> [目录] - 查看包日志并自动保存（带时间戳）
  alogcat-pid <包名/关键字> [文件]  - 按 PID 精确过滤包日志
  alogpid <包名>                    - 查看包的进程信息

过滤相关:
  aloglevel <级别> [包名]        - 查看指定级别的日志
  alogtag <TAG> [文件]           - 查看指定 TAG 的日志
  alogcrash [包名]               - 查看崩溃日志

导出相关:
  alogdump [目录]                - 导出当前所有日志到文件

模糊匹配示例:
  aloglist wechat                                 # 搜索包含 wechat 的应用
  alogcat wechat                                  # 模糊匹配并监控微信日志
  alogcat tencent                                 # 模糊匹配，如果多个会让你选择
  alogcat com.tencent.mm                          # 完整包名直接使用
  alogcat-save taobao                             # 模糊匹配淘宝并保存日志

标准示例:
  alogcat com.example.app                          # 实时查看包日志
  alogcat com.example.app ~/logs/app.log          # 查看并保存到指定文件
  alogcat-save com.example.app                    # 自动保存到 ~/android-logs/
  aloglevel E com.example.app                     # 只看该包的错误日志
  alogtag MainActivity ~/logs/activity.log        # 监控特定 TAG
  alogcrash com.example.app                       # 查看该包的崩溃信息
  alogdump                                        # 导出所有日志

EOF
}

# ==================== 自动补全配置 ====================

# 获取设备上所有包名的辅助函数（用于补全）
_alog_get_packages() {
    local packages
    packages=($(adb shell pm list packages 2>/dev/null | sed 's/package://' | sort))
    echo ${packages[@]}
}

# 获取正在运行的包名
_alog_get_running_packages() {
    local packages
    packages=($(adb shell ps 2>/dev/null | awk '{print $9}' | grep '\.' | sort -u))
    echo ${packages[@]}
}

# alogcat 命令补全
_alogcat() {
    local -a packages
    packages=(${(f)"$(_alog_get_packages)"})
    _arguments \
        '1:package name:compadd -a packages' \
        '2:log file:_files'
}

# alogcat-save 命令补全
_alogcat-save() {
    local -a packages
    packages=(${(f)"$(_alog_get_packages)"})
    _arguments \
        '1:package name:compadd -a packages' \
        '2:log directory:_directories'
}

# alogcat-pid 命令补全
_alogcat-pid() {
    local -a packages
    packages=(${(f)"$(_alog_get_running_packages)"})
    _arguments \
        '1:package name:compadd -a packages' \
        '2:log file:_files'
}

# alogpid 命令补全
_alogpid() {
    local -a packages
    packages=(${(f)"$(_alog_get_packages)"})
    _arguments '1:package name:compadd -a packages'
}

# aloglevel 命令补全
_aloglevel() {
    local -a levels packages
    levels=('V:Verbose' 'D:Debug' 'I:Info' 'W:Warning' 'E:Error')
    packages=(${(f)"$(_alog_get_packages)"})
    
    _arguments \
        '1:log level:_describe "log level" levels' \
        '2:package name:compadd -a packages'
}

# alogcrash 命令补全
_alogcrash() {
    local -a packages
    packages=(${(f)"$(_alog_get_packages)"})
    _arguments '1:package name:compadd -a packages'
}

# alogtag 命令补全
_alogtag() {
    _arguments \
        '1:tag name:' \
        '2:log file:_files'
}

# alogdump 命令补全
_alogdump() {
    _arguments '1:log directory:_directories'
}

# aloglist 命令补全
_aloglist() {
    _arguments '1:search keyword:'
}

# alogps 命令补全  
_alogps() {
    _arguments '1:search keyword:'
}

# 注册补全函数
compdef _alogcat alogcat
compdef _alogcat-save alogcat-save
compdef _alogcat-pid alogcat-pid
compdef _alogpid alogpid
compdef _aloglevel aloglevel
compdef _alogcrash alogcrash
compdef _alogtag alogtag
compdef _alogdump alogdump
compdef _aloglist aloglist
compdef _alogps alogps
