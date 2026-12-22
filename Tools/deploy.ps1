<#
    deploy.ps1 - Copy GlassChat (and optionally ChatProbe) into the Forever AddOns folder.

    The repo keeps "## Version: @project-version@" for the packager; the deployed
    copy gets "dev". The repo copy is never modified.

    ChatProbe is a ForeverProbe module: -Probe and -ProbeOnly hand it to the
    ForeverProbe checkout's own Tools\deploy.ps1 -Module ($env:FOREVERPROBE,
    else ..\ForeverProbe; #163). It checks the module (its TOC's files,
    luac -p), deploys the host, copies only what the TOC lists, stamps the
    copied TOC with ## X-FP-Commit, lints the globals and removes files the TOC
    no longer lists. A refusal copies nothing.

    LibGlass-1.0 and LibAccountSync-1.0 are embedded. The packager fetches them
    into Libs\ (.pkgmeta externals); for a dev copy this script hands that job
    to each library checkout's own deploy.ps1, which checks the checkout, copies
    only the shipped files and prints its commit.

    Which checkouts (#164): each library at its .pkgmeta pin, what the release
    ships. The shared Use-LibAt.ps1 -Pin -KeepSet makes clean cached copies at
    the pins and prints each one's commit; with -PassThru it sets nothing in the
    session. A variable already set wins ($env:LIBGLASS, $env:LIBACCOUNTSYNC), so
    Use-LibAt.ps1 -Lib LibGlass -PR <n> -Deploy deploys that pull request. If a
    pin can't be resolved, nothing is deployed. -SiblingLibs skips the pins, to
    try local library work: each library is then its variable, else the sibling
    checkout, on whatever branch it is.

    Usage:
        pwsh Tools/deploy.ps1               # GlassChat
        pwsh Tools/deploy.ps1 -Probe        # ...and ChatProbe
        pwsh Tools/deploy.ps1 -ProbeOnly    # just ChatProbe
        pwsh Tools/deploy.ps1 -SiblingLibs  # with ..\LibGlass and ..\LibAccountSync as they are
        pwsh Tools/deploy.ps1 -AddOnsPath "D:\...\_forever_\Interface\AddOns"
#>

param(
    [string]$AddOnsPath = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns",
    [switch]$Probe,
    [switch]$ProbeOnly,
    [switch]$SiblingLibs
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path $AddOnsPath)) { Write-Error "AddOns path not found: $AddOnsPath"; exit 1 }

. (Join-Path $PSScriptRoot "LibGlassPin.ps1")
$ForeverProbe = if ($env:FOREVERPROBE) { $env:FOREVERPROBE } else { Join-Path (Split-Path -Parent $RepoRoot) "ForeverProbe" }

# The two library checkouts, LibGlass then LibAccountSync. Without -SiblingLibs
# each must come back from Use-LibAt.ps1, or the deploy stops here: never a
# silent sibling.
function Get-LibRoots {
    if ($SiblingLibs) {
        $parent = Split-Path -Parent $RepoRoot
        $(if ($env:LIBGLASS) { $env:LIBGLASS } else { Join-Path $parent "LibGlass" })
        $(if ($env:LIBACCOUNTSYNC) { $env:LIBACCOUNTSYNC } else { Join-Path $parent "LibAccountSync" })
        return
    }
    $useLibAt = "C:\Projects\WoW\References\Tools\Use-LibAt.ps1"
    Write-Host "Libraries at their .pkgmeta pins (-SiblingLibs for the sibling checkouts):" -ForegroundColor Cyan
    $libs = $null
    try {
        $global:LASTEXITCODE = 0
        $libs = & $useLibAt -Repo $RepoRoot -Pin -KeepSet -PassThru |
            Where-Object { $_ -is [Collections.IDictionary] } | Select-Object -Last 1
        if ($LASTEXITCODE -ne 0) { $libs = $null }
    } catch {
        Write-Host $_.Exception.Message -ForegroundColor Red
    }
    $missing = @("LIBGLASS", "LIBACCOUNTSYNC") | Where-Object { -not ($libs -and $libs[$_]) }
    if ($missing) {
        Write-Error "the libraries' pins could not be resolved by $useLibAt (no $($missing -join ', ')); nothing was deployed (-SiblingLibs deploys the sibling checkouts)"
        exit 1
    }
    $libs["LIBGLASS"]
    $libs["LIBACCOUNTSYNC"]
}

function Deploy-Addon {
    $dest = Join-Path $AddOnsPath "GlassChat"
    # Only the addon needs the libraries: -ProbeOnly works without them (review of #30).
    $LibGlass, $LibSync = Get-LibRoots
    if (-not (Test-Path -LiteralPath (Join-Path $LibGlass "Tools\deploy.ps1"))) {
        Write-Error "LibGlass checkout not found at $LibGlass (clone github.com/Spotnick2/LibGlass there, or set `$env:LIBGLASS)"
        exit 1
    }
    if (-not (Test-Path -LiteralPath (Join-Path $LibSync "Tools\deploy.ps1"))) {
        Write-Error "LibAccountSync checkout not found at $LibSync (clone github.com/Spotnick2/LibAccountSync there, or set `$env:LIBACCOUNTSYNC)"
        exit 1
    }
    Write-LibGlassPinStatus $RepoRoot $LibGlass "this deploy tests a library the release won't ship"
    # The library first: its deploy checks the checkout and may refuse, and a
    # refusal must leave the deployed addon as it was (a new TOC naming a
    # library that never arrived loads no frames at all).
    & pwsh -NoProfile -File (Join-Path $LibGlass "Tools\deploy.ps1") -Addon GlassChat -AddOnsPath $AddOnsPath
    if ($LASTEXITCODE -ne 0) { Write-Error "LibGlass deploy refused; GlassChat was not touched"; exit 1 }
    # LibAccountSync-1.0 the same way (Spam & Ignore's list copy, #33).
    Write-LibGlassPinStatus $RepoRoot $LibSync "this deploy tests a library the release won't ship" "Libs/LibAccountSync-1.0"
    & pwsh -NoProfile -File (Join-Path $LibSync "Tools\deploy.ps1") -Addon GlassChat -AddOnsPath $AddOnsPath
    if ($LASTEXITCODE -ne 0) { Write-Error "LibAccountSync deploy refused; GlassChat was not touched"; exit 1 }
    Write-Host "Deploying GlassChat -> $dest" -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    $files = @("GlassChat.toc") + (Get-ChildItem -LiteralPath $RepoRoot -Filter "*.lua" | Select-Object -ExpandProperty Name)
    foreach ($f in $files) {
        $src = Join-Path $RepoRoot $f
        if ($f -like "*.toc") {
            (Get-Content -LiteralPath $src -Raw) -replace '## Version: @project-version@', '## Version: dev' |
                Set-Content -LiteralPath (Join-Path $dest $f) -NoNewline
        } else {
            Copy-Item -LiteralPath $src -Destination (Join-Path $dest $f) -Force
        }
        Write-Host "  $f"
    }
    # A Lua file removed from the repo must not linger where the client finds it.
    Get-ChildItem -LiteralPath $dest -File | Where-Object { $files -notcontains $_.Name } | ForEach-Object {
        Write-Host "  removing stale $($_.Name)" -ForegroundColor DarkYellow
        Remove-Item -LiteralPath $_.FullName -Force
    }

    # The textures now ship inside Libs\LibGlass-1.0\Media; the old folder is dead weight.
    $oldMedia = Join-Path $dest "Media"
    if (Test-Path -LiteralPath $oldMedia) {
        Write-Host "  removing stale Media\ (textures now come from LibGlass)" -ForegroundColor DarkYellow
        Remove-Item -LiteralPath $oldMedia -Recurse -Force
    }

    # Each plugin is its own addon, deployed under its TOC's name (the
    # packager's move-folders does the same for releases).
    $pluginRoot = Join-Path $RepoRoot "Plugins"
    if (Test-Path $pluginRoot) {
        foreach ($dir in Get-ChildItem -LiteralPath $pluginRoot -Directory) {
            $toc = Get-ChildItem -LiteralPath $dir.FullName -Filter "*.toc" | Select-Object -First 1
            if (-not $toc) { Write-Host "  skipping Plugins\$($dir.Name): no .toc" -ForegroundColor DarkYellow; continue }
            $pdest = Join-Path $AddOnsPath $toc.BaseName
            New-Item -ItemType Directory -Force -Path $pdest | Out-Null
            foreach ($f in Get-ChildItem -LiteralPath $dir.FullName -File) {
                if ($f.Extension -eq ".toc") {
                    (Get-Content -LiteralPath $f.FullName -Raw) -replace '## Version: @project-version@', '## Version: dev' |
                        Set-Content -LiteralPath (Join-Path $pdest $f.Name) -NoNewline
                } else {
                    Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $pdest $f.Name) -Force
                }
            }
            Write-Host "  plugin $($toc.BaseName)"
        }
    }
}

function Deploy-Probe {
    $hostDeploy = Join-Path $ForeverProbe "Tools\deploy.ps1"
    if (-not (Test-Path -LiteralPath $hostDeploy)) {
        Write-Error "ForeverProbe checkout not found at $ForeverProbe (clone github.com/Spotnick2/ForeverProbe there, or set `$env:FOREVERPROBE)"
        exit 1
    }
    # A checkout from before ForeverProbe#47 has no -Module: it would deploy
    # only the host and exit 0 (GlassPanel's deploy has the same guard).
    if (-not (Get-Command -Name $hostDeploy).Parameters.ContainsKey("Module")) {
        Write-Error "ForeverProbe at $ForeverProbe has no deploy.ps1 -Module (ForeverProbe#47): update that checkout"
        exit 1
    }
    & pwsh -NoProfile -File $hostDeploy -AddOnsPath $AddOnsPath -Module (Join-Path $RepoRoot "Tools\ChatProbe")
    if ($LASTEXITCODE -ne 0) { Write-Error "probe deploy refused (ChatProbe)"; exit 1 }
}

if (-not $ProbeOnly) { Deploy-Addon }
if ($Probe -or $ProbeOnly) { Deploy-Probe }

Write-Host ""
Write-Host "Changed or new files, a brand-new addon folder included: /reload is enough (porting guide, 2026-10-09)." -ForegroundColor Yellow
Write-Host "In game:  /console scriptErrors 1   then   /gchat help   (probe: /fp chat, its lines in /fp)" -ForegroundColor Green
