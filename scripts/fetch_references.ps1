# Fetch read-only reference repos into references\ (git-ignored).
# Windows equivalent of scripts/fetch_references.sh. Safe to re-run.
# Run from anywhere:  powershell -ExecutionPolicy Bypass -File scripts\fetch_references.ps1
$ErrorActionPreference = 'Stop'

$Root   = Split-Path -Parent $PSScriptRoot
$RefDir = Join-Path $Root 'references'
$GitIgnore = Join-Path $Root '.gitignore'

# Make sure references/ is git-ignored before cloning anything.
if (-not (Test-Path $GitIgnore)) { New-Item -ItemType File -Path $GitIgnore | Out-Null }
if (-not (Select-String -Path $GitIgnore -Pattern '^references/$' -Quiet)) {
    Add-Content -Path $GitIgnore -Value "`n# Read-only reference repos`nreferences/"
    Write-Host 'Added references/ to .gitignore'
}
New-Item -ItemType Directory -Force -Path $RefDir | Out-Null
# Keep Godot from importing these repos as part of the game (it would try to load their addons).
New-Item -ItemType File -Force -Path (Join-Path $RefDir '.gdignore') | Out-Null

$Repos = @(
    @{ Name = 'JoltPhysics';        Url = 'https://github.com/jrouwe/JoltPhysics.git';                 Flags = @() },
    @{ Name = 'Terrain3D';          Url = 'https://github.com/TokisanGames/Terrain3D.git';             Flags = @() },
    @{ Name = 'EffekseerForGodot4'; Url = 'https://github.com/effekseer/EffekseerForGodot4.git';       Flags = @('--recursive', '--shallow-submodules') },
    @{ Name = 'recastnavigation';   Url = 'https://github.com/recastnavigation/recastnavigation.git'; Flags = @() }
)

foreach ($r in $Repos) {
    $dest = Join-Path $RefDir $r.Name
    if (Test-Path (Join-Path $dest '.git')) {
        Write-Host "skip   $($r.Name) (already cloned)"
        continue
    }
    Write-Host "clone  $($r.Name)"
    # Skip Git LFS downloads: binary assets stay as small pointer files (fine for reading code).
    $env:GIT_LFS_SKIP_SMUDGE = '1'
    $gitArgs = @('-c', 'filter.lfs.process=', '-c', 'filter.lfs.smudge=', '-c', 'filter.lfs.required=false',
                 'clone', '--depth', '1') + $r.Flags + @($r.Url, $dest)
    & git @gitArgs
    if ($LASTEXITCODE -ne 0) {
        Remove-Item -Recurse -Force $dest -ErrorAction SilentlyContinue  # don't leave a half-cloned repo
        throw "git clone failed for $($r.Name)"
    }
}

Write-Host "Done. Reference repos are in $RefDir (read-only; see docs\REFERENCES.md)."
