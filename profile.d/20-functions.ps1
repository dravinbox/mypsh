# Windows Terminal 分屏快捷函数。
# 默认布局会在当前目录下打开多个 PowerShell 面板；lo v 30 / lo h 40 可控制分屏比例。
function lo {
    param(
        [string]$Layout,
        [string]$Percent = '50'
    )

    # ProviderPath 可以拿到文件系统真实路径，避免 wt 不认识 PowerShell provider 路径。
    $startDir = (Get-Location).ProviderPath

    switch ($Layout) {
        '2' {
            # 常用三窗格布局：左侧大窗格，右侧上下分屏。
            wt -w 0 split-pane -V -p 'PowerShell' -s 0.8 -d "$startDir" `; split-pane -H -p 'PowerShell' -s 0.3 -d "$startDir"
            return
        }
        'v' {
            # 垂直切分：左右两个窗格。
            if ($Percent -notmatch '^\d+$' -or [int]$Percent -lt 1 -or [int]$Percent -gt 99) {
                Write-Host 'Usage: lo v [1-99]'
                return
            }
            $size = [int]$Percent / 100
            wt -w 0 split-pane -H -p 'PowerShell' -s $size -d "$startDir"
            return
        }
        'h' {
            # 水平切分：上下两个窗格。
            if ($Percent -notmatch '^\d+$' -or [int]$Percent -lt 1 -or [int]$Percent -gt 99) {
                Write-Host 'Usage: lo h [1-99]'
                return
            }
            $size = [int]$Percent / 100
            wt -w 0 split-pane -V -p 'PowerShell' -s $size -d "$startDir"
            return
        }
    }

    wt -w 0 split-pane -V -p 'PowerShell' -d "$startDir" `; split-pane -H -p 'PowerShell' -s 0.4 -d "$startDir" `; split-pane -V -p 'PowerShell' -d "$startDir"
}

function Resolve-CodexCommand {
    # 当前 profile 定义了 codex 函数，会遮住 npm 全局安装的 codex。
    # 所以这里优先显式查找 codex.cmd/codex.ps1，避免误调用到函数自身。
    $command = Get-Command codex.cmd -ErrorAction SilentlyContinue
    if ($command) {
        return $command.Source
    }

    $command = Get-Command codex.ps1 -ErrorAction SilentlyContinue
    if ($command) {
        return $command.Source
    }

    $null
}

# 优先调用已安装的 Codex CLI；没有全局命令时才用 npx 临时执行。
function codex {
    $codexCommand = Resolve-CodexCommand
    if ($codexCommand) {
        & $codexCommand @args
        return
    }

    npx --yes '@openai/codex' @args
}

# 高权限/免确认模式的 Codex 快捷入口，只在明确需要完全本地权限时使用。
function codexf {
    $codexCommand = Resolve-CodexCommand
    if ($codexCommand) {
        & $codexCommand --sandbox danger-full-access --ask-for-approval never @args
        return
    }

    npx --yes '@openai/codex' --sandbox danger-full-access --ask-for-approval never @args
}

# 根据端口查监听进程，排查本地服务端口占用时使用。
function portpid {
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [int]$Port
    )

    # 只看 Listen 状态，避免把已经建立的外连连接误判为服务端口占用。
    $connections = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
    if (-not $connections) {
        Write-Host "No process is listening on port $Port."
        return
    }

    $connections |
        Select-Object -ExpandProperty OwningProcess -Unique |
        ForEach-Object {
            $processId = $_
            # Win32_Process 能拿到完整 CommandLine，比 Get-Process 更适合定位启动命令。
            $process = Get-CimInstance Win32_Process -Filter "ProcessId=$processId" -ErrorAction SilentlyContinue
            [PSCustomObject]@{
                Port = $Port
                PID = $processId
                Name = $process.Name
                CommandLine = $process.CommandLine
            }
        } |
        Format-Table -AutoSize -Wrap
}
