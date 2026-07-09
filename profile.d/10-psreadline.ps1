# PSReadLine 负责命令行编辑体验，例如历史记录、补全和预测建议。
Import-Module PSReadLine -ErrorAction SilentlyContinue

if (Get-Command Set-PSReadLineOption -ErrorAction SilentlyContinue) {
    # 避免历史记录里连续保存重复命令。
    Set-PSReadLineOption -HistoryNoDuplicates

    # 预测建议依赖真实终端的 VT 输出能力；在重定向/自动化执行时启用会报错。
    if (-not [Console]::IsOutputRedirected) {
        Set-PSReadLineOption -PredictionSource History -ErrorAction SilentlyContinue
        Set-PSReadLineOption -PredictionViewStyle InlineView -ErrorAction SilentlyContinue
    }

    # 禁用提示音，避免误按键时终端发声。
    Set-PSReadLineOption -BellStyle None -ErrorAction SilentlyContinue
}
