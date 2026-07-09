# zoxide 是智能目录跳转工具，这里把命令名配置成 j。
# winget 安装的可执行文件有时只放在 WinGet\Links，下方逻辑会补到 PATH。
if (-not (Get-Command zoxide -ErrorAction SilentlyContinue)) {
    $zoxideWingetLinks = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'
    if (Test-Path (Join-Path $zoxideWingetLinks 'zoxide.exe')) {
        $env:Path = "$zoxideWingetLinks;$env:Path"
    }
}

if (Get-Command zoxide -ErrorAction SilentlyContinue) {
    # init 输出的是一段 PowerShell 脚本，Invoke-Expression 后才会注册 j 函数和补全。
    Invoke-Expression (& { (zoxide init powershell --cmd j | Out-String) })
}
