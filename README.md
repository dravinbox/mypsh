# mypsh

Portable PowerShell 7 profile and dependency manifest.

## Restore on another machine

Run from this directory in PowerShell 7:

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned -Force
.\install.ps1
```

The installer:

- installs PowerShell modules from `manifests/powershell-modules.psd1`
- installs native tools from `manifests/native-tools.json` with `winget`
- installs npm global packages from `manifests/npm-global-packages.json`
- backs up the existing `$PROFILE`
- writes a small `$PROFILE` loader that dot-sources `profile.ps1` in this repo

To only wire the profile loader and skip package installation:

```powershell
.\install.ps1 -SkipPackages
```

## Layout

```text
profile.ps1                         Repo profile entrypoint
profile.d/10-psreadline.ps1          PSReadLine setup
profile.d/20-functions.ps1           lo, codex, codexf, portpid
profile.d/40-prompt.ps1              Async Git prompt
profile.d/50-zoxide.ps1              zoxide initialization
manifests/powershell-modules.psd1    PowerShell module manifest
manifests/native-tools.json          winget package manifest
manifests/npm-global-packages.json    npm global package manifest
install.ps1                          Restore script
```

Edit files under `profile.d` instead of editing `$PROFILE` directly.
