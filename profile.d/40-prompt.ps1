# 自定义轻量 prompt：显示当前路径和紧凑 Git 状态。
# Git 状态可能比较慢，所以这里用后台 ThreadJob 异步刷新，避免每次回车都卡住。
if (-not $global:GitPromptCache) {
    $global:GitPromptCache = @{}
}
if (-not $global:GitPromptJobs) {
    $global:GitPromptJobs = @{}
}

function Get-GitRepositoryRoot {
    param([Parameter(Mandatory = $true)][string]$Path)

    # 从当前目录向上查找 .git，兼容在仓库子目录里启动终端的场景。
    $item = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if (-not $item) {
        return $null
    }

    $directory = if ($item.PSIsContainer) { $item } else { $item.Directory }
    while ($directory) {
        if (Test-Path -LiteralPath (Join-Path $directory.FullName '.git')) {
            return $directory.FullName
        }

        $directory = $directory.Parent
    }

    $null
}

function Resolve-GitDirectory {
    param([Parameter(Mandatory = $true)][string]$RepoPath)

    $gitPath = Join-Path $RepoPath '.git'
    if (Test-Path -LiteralPath $gitPath -PathType Container) {
        return $gitPath
    }

    # worktree/submodule 的 .git 可能是一个文本文件，里面用 gitdir 指向真实目录。
    if (Test-Path -LiteralPath $gitPath -PathType Leaf) {
        $gitFile = Get-Content -LiteralPath $gitPath -TotalCount 1 -ErrorAction SilentlyContinue
        if ($gitFile -match '^gitdir:\s*(?<gitdir>.+)$') {
            $gitDir = $Matches.gitdir.Trim()
            if ([System.IO.Path]::IsPathRooted($gitDir)) {
                return $gitDir
            }

            return [System.IO.Path]::GetFullPath((Join-Path $RepoPath $gitDir))
        }
    }

    $null
}

function Get-GitBranchFromFiles {
    param([Parameter(Mandatory = $true)][string]$RepoPath)

    # 只读 HEAD 文件拿分支名，比直接调用 git 更快，适合作为首次渲染的兜底信息。
    $gitDirectory = Resolve-GitDirectory -RepoPath $RepoPath
    if (-not $gitDirectory) {
        return $null
    }

    $headPath = Join-Path $gitDirectory 'HEAD'
    $head = Get-Content -LiteralPath $headPath -TotalCount 1 -ErrorAction SilentlyContinue
    if ([string]::IsNullOrWhiteSpace($head)) {
        return $null
    }

    if ($head -match '^ref:\s*refs/heads/(?<branch>.+)$') {
        return $Matches.branch
    }

    if ($head -match '^[0-9a-f]{7,40}$') {
        return "detached:$($head.Substring(0, 7))"
    }

    $null
}

function Receive-GitPromptJobs {
    # 每次绘制 prompt 前收割已经完成的后台任务，并把结果写入缓存。
    foreach ($key in @($global:GitPromptJobs.Keys)) {
        $job = $global:GitPromptJobs[$key]
        if ($job.State -notin @('Completed', 'Failed', 'Stopped')) {
            continue
        }

        $result = Receive-Job -Job $job -ErrorAction SilentlyContinue | Select-Object -Last 1
        if ($result -and $result.Info) {
            $global:GitPromptCache[$key] = $result.Info
        }

        Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
        $global:GitPromptJobs.Remove($key)
    }
}

function Start-GitPromptRefresh {
    param([Parameter(Mandatory = $true)][string]$RepoPath)

    # 没有 git 或 ThreadJob 时直接降级，不影响 shell 正常启动。
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        return
    }
    if (-not (Get-Command Start-ThreadJob -ErrorAction SilentlyContinue)) {
        return
    }

    $key = $RepoPath.ToLowerInvariant()
    if ($global:GitPromptJobs.ContainsKey($key)) {
        # 同一个仓库已经有刷新任务时不重复启动，避免后台任务堆积。
        return
    }

    $global:GitPromptJobs[$key] = Start-ThreadJob -ArgumentList $RepoPath -ScriptBlock {
        param([string]$RepoPath)

        # 真正较慢的 git status 放在后台执行，主 prompt 先显示缓存或分支占位。
        $status = @(git -C $RepoPath status --short --branch 2>$null)
        if ($LASTEXITCODE -ne 0 -or $status.Count -eq 0) {
            return [PSCustomObject]@{ RepoPath = $RepoPath; Info = $null }
        }

        # 第一行包含分支名和 ahead/behind 信息，后续行表示文件状态。
        $branchLine = $status | Select-Object -First 1
        $branchText = $branchLine -replace '^##\s*', ''
        $branch = $branchText
        if ($branchText -match '^(?<branch>.+?)(?:\.\.\.| \[|$)') {
            $branch = $Matches.branch
        }
        if ($branch -eq 'HEAD (no branch)') {
            $commit = git -C $RepoPath rev-parse --short HEAD 2>$null
            if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($commit)) {
                $branch = "detached:$commit"
            }
        }

        $sync = $null
        if ($branchLine -match '\[(?<sync>[^\]]+)\]') {
            $sync = $Matches.sync
        }

        $staged = 0
        $modified = 0
        $untracked = 0
        $conflicts = 0

        # 统计 Git short status 的索引区、工作区、未跟踪和冲突数量。
        foreach ($line in ($status | Select-Object -Skip 1)) {
            if ($line.StartsWith('??')) {
                $untracked++
                continue
            }

            $indexStatus = $line[0]
            $workTreeStatus = $line[1]

            if ($indexStatus -eq 'U' -or $workTreeStatus -eq 'U') {
                $conflicts++
                continue
            }

            if ($indexStatus -ne ' ' -and $indexStatus -ne '?') {
                $staged++
            }

            if ($workTreeStatus -ne ' ' -and $workTreeStatus -ne '?') {
                $modified++
            }
        }

        $parts = @($branch)
        if (-not [string]::IsNullOrWhiteSpace($sync)) {
            $parts += $sync
        }

        if ($conflicts -gt 0) {
            $parts += "conflict:$conflicts"
        }

        if ($staged -gt 0) {
            $parts += "staged:$staged"
        }

        if ($modified -gt 0) {
            $parts += "mod:$modified"
        }

        if ($untracked -gt 0) {
            $parts += "new:$untracked"
        }

        if ($conflicts -eq 0 -and $staged -eq 0 -and $modified -eq 0 -and $untracked -eq 0) {
            $parts += 'clean'
        }

        [PSCustomObject]@{
            RepoPath = $RepoPath
            Info = "[$($parts -join ' | ')]"
        }
    }
}

function prompt {
    # PowerShell 每次显示命令提示符都会调用这个函数。
    Receive-GitPromptJobs

    $currentPath = (Get-Location).Path
    $repoRoot = Get-GitRepositoryRoot -Path $currentPath
    $gitInfo = $null

    if ($repoRoot) {
        $key = $repoRoot.ToLowerInvariant()
        if ($global:GitPromptCache.ContainsKey($key)) {
            $gitInfo = $global:GitPromptCache[$key]
        }
        else {
            # 第一次进入仓库时先显示分支和省略号，下一次 prompt 再显示完整状态。
            $branch = Get-GitBranchFromFiles -RepoPath $repoRoot
            $gitInfo = if ($branch) { "[$branch ...]" } else { '[...]' }
        }

        # 触发下一轮异步刷新，不阻塞当前 prompt 绘制。
        Start-GitPromptRefresh -RepoPath $repoRoot
    }

    Write-Host $currentPath -NoNewline -ForegroundColor Green
    if ($gitInfo) {
        Write-Host " $gitInfo" -ForegroundColor Cyan
    }
    else {
        Write-Host ''
    }

    "🎃 "
}
