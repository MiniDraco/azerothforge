# ==================================================================
#  02-texture-convert.ps1
#  Batch BLP <-> PNG converter + patch-MPQ packer for WoW 3.3.5a.
#
#  This is a standalone helper you can run by hand to understand each
#  stage of the texture pipeline before build.ps1 automates it.
#
#  USAGE:
#    # Extract every .blp in a folder to .png (so you can paint them):
#    powershell -ExecutionPolicy Bypass -File 02-texture-convert.ps1 -Mode blp2png -In .\extracted
#
#    # Convert every .png back to .blp (DXT5), ready to pack:
#    powershell -ExecutionPolicy Bypass -File 02-texture-convert.ps1 -Mode png2blp -In .\20-source\textures
#
#    # List what will go into the patch (dry run, shows internal paths):
#    powershell -ExecutionPolicy Bypass -File 02-texture-convert.ps1 -Mode list -In .\20-source\textures
# ==================================================================

param(
    [ValidateSet('blp2png','png2blp','list')]
    [string]$Mode = 'list',

    # Folder to walk recursively.
    [string]$In = ".\20-source\textures",

    # Path to BLPConverter.exe (handles BOTH directions by file extension).
    # Grab it from the 00-tools folder of the ModKit.
    [string]$BlpConverter = ".\00-tools\BLPConverter\blpconverter.exe",

    # DXT compression for png2blp. DXT5 = full 8-bit alpha (safest default).
    # DXT1 = 1-bit alpha (smaller, for fully-opaque art).
    [ValidateSet('DXT1','DXT3','DXT5')]
    [string]$Format = 'DXT5'
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $In)) {
    Write-Error "Input folder not found: $In"
    exit 1
}

function Resolve-InternalPath($file, $root) {
    # The MPQ-internal path is the path RELATIVE to the textures root,
    # using BACKSLASHES (WoW is a Windows engine).
    $rel = (Resolve-Path $file).Path.Substring((Resolve-Path $root).Path.Length).TrimStart('\','/')
    return ($rel -replace '/', '\')
}

switch ($Mode) {

    'list' {
        Write-Host "Files that would be packed (internal MPQ path):" -ForegroundColor Cyan
        Get-ChildItem -Path $In -Recurse -Include *.blp,*.png -File | ForEach-Object {
            $internal = Resolve-InternalPath $_.FullName $In
            # png will be converted to blp, so show the .blp name it lands as
            $internal = $internal -replace '\.png$', '.blp'
            "  $internal"
        }
    }

    'blp2png' {
        if (-not (Test-Path $BlpConverter)) { Write-Error "BLPConverter not found: $BlpConverter"; exit 1 }
        $blps = Get-ChildItem -Path $In -Recurse -Include *.blp -File
        Write-Host "Extracting $($blps.Count) .blp -> .png ..." -ForegroundColor Cyan
        foreach ($b in $blps) {
            & $BlpConverter $b.FullName | Out-Null
            Write-Host "  $($b.Name) -> $([System.IO.Path]::ChangeExtension($b.Name,'png'))"
        }
    }

    'png2blp' {
        if (-not (Test-Path $BlpConverter)) { Write-Error "BLPConverter not found: $BlpConverter"; exit 1 }
        $pngs = Get-ChildItem -Path $In -Recurse -Include *.png -File
        Write-Host "Converting $($pngs.Count) .png -> .blp ($Format) ..." -ForegroundColor Cyan
        foreach ($p in $pngs) {
            # sanity: warn on non-power-of-two dimensions (WoW textures must be 2^n)
            try {
                Add-Type -AssemblyName System.Drawing
                $img = [System.Drawing.Image]::FromFile($p.FullName)
                $w = $img.Width; $h = $img.Height; $img.Dispose()
                function IsPow2($n){ return ($n -band ($n-1)) -eq 0 }
                if (-not (IsPow2 $w) -or -not (IsPow2 $h)) {
                    Write-Warning "  $($p.Name) is ${w}x${h} -- NOT a power of two. It may render corrupt!"
                }
            } catch {}
            & $BlpConverter "/FORMAT:$Format" $p.FullName | Out-Null
            Write-Host "  $($p.Name) -> $([System.IO.Path]::ChangeExtension($p.Name,'blp'))"
        }
        Write-Host "Done. Now pack the .blp files into patch-<X>.MPQ with MPQ Editor (or build.ps1)." -ForegroundColor Green
    }
}
