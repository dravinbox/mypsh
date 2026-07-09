# PowerShell 7 配置与插件管理整理

记录时间：2026-07-09

## 结论

PowerShell 7 生态里没有像 `oh-my-zsh` 那样的事实标准插件管理器。更稳妥的做法是把管理拆成三层：

1. PowerShell 模块：用官方 `PSResourceGet`
2. 原生命令行工具：用 `winget` 或 Scoop
3. `$PROFILE` 配置：拆成 `profile.d` 多文件加载，避免单个 profile 越来越大

推荐组合：

```text
PSResourceGet  管 PowerShell 模块
winget/Scoop   管原生 CLI 工具
profile.d      管启动配置拆分
chezmoi/Git    管 dotfiles 同步
```

## PowerShell 模块管理

推荐使用 `Microsoft.PowerShell.PSResourceGet` 管理 PowerShell 模块和脚本。

常用命令：

```powershell
Install-PSResource PSReadLine
Install-PSResource Terminal-Icons
Install-PSResource posh-git
Install-PSResource PSFzf

Update-PSResource
Get-InstalledPSResource
```

官方文档：

https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.psresourceget/

## 原生 CLI 工具管理

像 `starship`、`fzf`、`zoxide` 这类工具不是纯 PowerShell 模块，更适合用 `winget` 或 Scoop 管理。

使用 `winget`：

```powershell
winget install Starship.Starship
winget install ajeetdsouza.zoxide
winget install junegunn.fzf
```

如果更偏向可迁移的开发环境，也可以使用 Scoop：

https://scoop.sh/

## 推荐的 Profile 结构

让 `$PROFILE` 只做入口，不直接堆所有配置。

`$PROFILE` 内容示例：

```powershell
$profileDir = Join-Path $HOME "Documents\PowerShell\profile.d"

if (Test-Path $profileDir) {
    Get-ChildItem $profileDir -Filter "*.ps1" | Sort-Object Name | ForEach-Object {
        . $_.FullName
    }
}
```

目录结构示例：

```text
Documents\PowerShell\
  Microsoft.PowerShell_profile.ps1
  profile.d\
    00-env.ps1
    10-modules.ps1
    20-aliases.ps1
    30-functions.ps1
    40-prompt.ps1
    50-completion.ps1
```

## 各配置文件职责

`00-env.ps1`：

```powershell
# 环境变量、PATH、默认编辑器等
$env:EDITOR = "code"
```

`10-modules.ps1`：

```powershell
Import-Module PSReadLine
Import-Module Terminal-Icons
Import-Module posh-git
```

`20-aliases.ps1`：

```powershell
Set-Alias ll Get-ChildItem
Set-Alias g git
```

`30-functions.ps1`：

```powershell
function croot {
    Set-Location E:\code
}
```

`40-prompt.ps1` 使用 `starship`：

```powershell
Invoke-Expression (&starship init powershell)
```

`50-completion.ps1`：

```powershell
# CLI 自动补全、fzf、zoxide 等初始化
Invoke-Expression (& { (zoxide init powershell | Out-String) })
```

zoxide 项目：

https://github.com/ajeetdsouza/zoxide

## Dotfiles 同步

单机使用时，直接用 Git repo 管理这些配置就够了。

多机器同步时，可以考虑 `chezmoi`：

https://chezmoi.io/

## 不推荐的方向

不建议优先寻找冷门的 PowerShell 插件管理器来统一管理所有东西。PowerShell 的生态更适合：

```text
官方模块管理 + 原生包管理 + profile 拆文件
```

这样长期维护成本更低，出问题时也更容易定位。
