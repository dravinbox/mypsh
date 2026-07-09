# 这个文件是仓库级 profile 入口。
# 真实的 PowerShell $PROFILE 只需要 dot-source 这个文件，后续配置都放在 profile.d。
$repoProfileDir = Join-Path -Path $PSScriptRoot -ChildPath 'profile.d'

if (Test-Path -LiteralPath $repoProfileDir -PathType Container) {
    # 按文件名排序加载，方便用 10/20/40 这样的前缀控制初始化顺序。
    Get-ChildItem -LiteralPath $repoProfileDir -Filter '*.ps1' |
        Sort-Object Name |
        ForEach-Object {
            # dot-source 后，函数、别名、变量会进入当前 PowerShell 会话。
            . $_.FullName
        }
}
