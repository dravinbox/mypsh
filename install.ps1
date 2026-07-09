[CmdletBinding()]
param(
    # 跳过所有依赖安装，只写入 profile loader。
    [switch]$SkipPackages,
    # 只跳过 PowerShell 模块安装，仍可安装 winget 原生命令。
    [switch]$SkipModules,
    # 只跳过 winget 原生命令安装，仍可安装 PowerShell 模块。
    [switch]$SkipWinget,
    # 只跳过 npm 全局包安装，仍可安装其他依赖。
    [switch]$SkipNpm,
    # 默认只接管当前 host 的 profile；加上该开关会接管 CurrentUserAllHosts。
    [switch]$AllHosts
)

$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
$moduleManifestPath = Join-Path $repoRoot 'manifests\powershell-modules.psd1'
$nativeToolsPath = Join-Path $repoRoot 'manifests\native-tools.json'
$npmPackagesPath = Join-Path $repoRoot 'manifests\npm-global-packages.json'

function Write-Step {
    param([string]$Message)
    Write-Host "==> $Message"
}

function Normalize-ProfileText {
    param([AllowNull()][string]$Text)

    if ($null -eq $Text) {
        return ''
    }

    # 比较 profile loader 时忽略 CRLF/LF 和末尾空白差异，避免重复运行时反复备份。
    ($Text -replace "`r`n?", "`n").TrimEnd()
}

function Install-ConfiguredPowerShellModules {
    # PowerShell 模块用 psd1 清单管理，便于固定最低版本和仓库来源。
    if (-not (Test-Path -LiteralPath $moduleManifestPath)) {
        return
    }

    $manifest = Import-PowerShellDataFile -LiteralPath $moduleManifestPath
    foreach ($module in $manifest.Modules) {
        $name = [string]$module.Name
        $version = [version][string]$module.Version
        $installed = Get-Module -ListAvailable -Name $name |
            Sort-Object Version -Descending |
            Select-Object -First 1

        # 已安装版本满足要求时跳过，保证脚本可以重复运行。
        if ($installed -and [version]$installed.Version -ge $version) {
            Write-Step "PowerShell module already present: $name $($installed.Version)"
            continue
        }

        Write-Step "Installing PowerShell module: $name $version"
        if (Get-Command Install-PSResource -ErrorAction SilentlyContinue) {
            # PowerShell 7 优先使用新的 PSResourceGet。
            Install-PSResource -Name $name -Version $version -Repository $module.Repository -Scope CurrentUser -TrustRepository -AcceptLicense
        }
        else {
            # 旧环境降级使用 PowerShellGet。
            Install-Module -Name $name -RequiredVersion $version -Repository $module.Repository -Scope CurrentUser -Force -AllowClobber
        }
    }
}

function Install-ConfiguredWingetPackages {
    # 原生命令行工具不放进 PowerShell 模块系统，统一交给 winget 安装。
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Warning 'winget was not found. Install native tools manually from manifests/native-tools.json.'
        return
    }
    if (-not (Test-Path -LiteralPath $nativeToolsPath)) {
        return
    }

    $manifest = Get-Content -LiteralPath $nativeToolsPath -Raw | ConvertFrom-Json
    foreach ($package in $manifest.packages) {
        $id = [string]$package.id
        Write-Step "Checking winget package: $id"
        $null = winget list --id $id --exact --accept-source-agreements
        if ($LASTEXITCODE -eq 0) {
            # winget 已能找到同 ID 包时跳过，避免重复安装。
            Write-Step "winget package already present: $id"
            continue
        }

        Write-Step "Installing winget package: $id"
        winget install --id $id --exact --source winget --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "winget install failed: $id"
        }
    }
}

function Install-ConfiguredNpmPackages {
    # npm 全局包单独管理；Node.js 自身仍由 winget 清单负责安装。
    if (-not (Get-Command npm -ErrorAction SilentlyContinue)) {
        Write-Warning 'npm was not found. Install Node.js first or run without -SkipWinget.'
        return
    }
    if (-not (Test-Path -LiteralPath $npmPackagesPath)) {
        return
    }

    $manifest = Get-Content -LiteralPath $npmPackagesPath -Raw | ConvertFrom-Json
    foreach ($package in $manifest.packages) {
        $name = [string]$package.name
        $version = [string]$package.version

        Write-Step "Checking npm global package: $name"
        $json = npm list -g $name --depth=0 --json 2>$null
        $installedVersion = $null
        if ($LASTEXITCODE -eq 0 -and $json) {
            $installed = $json | ConvertFrom-Json
            $installedVersion = $installed.dependencies.$name.version
        }

        if ($installedVersion -eq $version) {
            Write-Step "npm global package already present: $name@$installedVersion"
            continue
        }

        Write-Step "Installing npm global package: $name@$version"
        npm install -g "$name@$version"
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "npm install failed: $name@$version"
        }
    }
}

function Install-ProfileLoader {
    # profile loader 保持很薄，只负责跳转到本仓库的 profile.ps1。
    $targetProfile = if ($AllHosts) { $PROFILE.CurrentUserAllHosts } else { $PROFILE.CurrentUserCurrentHost }
    $targetDir = Split-Path -Parent $targetProfile
    New-Item -ItemType Directory -Force -Path $targetDir | Out-Null

    $profileEntry = Join-Path $repoRoot 'profile.ps1'
    $escapedProfileEntry = $profileEntry.Replace("'", "''")
    $desired = @"
# Managed by mypsh. Edit files under:
# $repoRoot
`$mypshProfile = '$escapedProfileEntry'
if (Test-Path -LiteralPath `$mypshProfile) {
    . `$mypshProfile
}
"@

    if (Test-Path -LiteralPath $targetProfile) {
        $current = Get-Content -LiteralPath $targetProfile -Raw
        if ((Normalize-ProfileText $current) -eq (Normalize-ProfileText $desired)) {
            Write-Step "Profile loader already installed: $targetProfile"
            return
        }

        # 覆盖前备份用户原来的 profile，避免丢失手写配置。
        $backup = "$targetProfile.backup-$(Get-Date -Format 'yyyyMMddHHmmss')"
        Copy-Item -LiteralPath $targetProfile -Destination $backup
        Write-Step "Backed up existing profile: $backup"
    }

    Set-Content -LiteralPath $targetProfile -Value $desired -Encoding utf8
    Write-Step "Installed profile loader: $targetProfile"
}

if (-not $SkipPackages -and -not $SkipModules) {
    Install-ConfiguredPowerShellModules
}

if (-not $SkipPackages -and -not $SkipWinget) {
    Install-ConfiguredWingetPackages
}

if (-not $SkipPackages -and -not $SkipNpm) {
    Install-ConfiguredNpmPackages
}

Install-ProfileLoader
