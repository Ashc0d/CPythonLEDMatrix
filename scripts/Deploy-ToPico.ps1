[CmdletBinding()]
param(
    [string]$GifPath,
    [string]$Drive = "D:",
    [int]$Width = 64,
    [int]$Height = 64,
    [ValidateSet("Crop", "Letterbox", "Stretch")]
    [string]$Fit = "Crop",
    [int]$MaxFrames = 0,
    [switch]$SkipConvert,
    [switch]$NoCopy
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Resolve-Path (Join-Path $ScriptDir "..")
$BuildDir = Join-Path $ProjectRoot "build\pico-gif"
$FrameDir = Join-Path $BuildDir "gif_frames"
$TextLibSource = "C:\Users\ashc0d\Downloads\RGB-Matrix-P3-64x64-Demo\RGB-Matrix-P3-64x64-Demo\Pico\CircuitPython\lib\adafruit_display_text"
$RequestsLibSource = "C:\Users\ashc0d\Downloads\adafruit-circuitpython-bundle-10.x-mpy-20260526\adafruit-circuitpython-bundle-10.x-mpy-20260526\lib\adafruit_requests.mpy"

if (-not $GifPath) {
    $gifSearchRoots = @(
        $ProjectRoot,
        (Join-Path $ProjectRoot "gifs")
    ) | Where-Object { Test-Path $_ } | Select-Object -Unique
    $gifs = $gifSearchRoots |
        ForEach-Object { Get-ChildItem -Path $_ -Filter "*.gif" -File } |
        Sort-Object LastWriteTime -Descending
    if ($gifs.Count -eq 0) {
        throw "No GIF path was provided and no .gif file exists in $ProjectRoot or $ProjectRoot\gifs"
    }
    $GifPath = $gifs[0].FullName
}

$GifPath = (Resolve-Path $GifPath).Path

function Assert-SafeChildPath {
    param(
        [string]$Path,
        [string]$Parent
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $fullParent = [System.IO.Path]::GetFullPath($Parent)
    if (-not $fullParent.EndsWith([System.IO.Path]::DirectorySeparatorChar)) {
        $fullParent += [System.IO.Path]::DirectorySeparatorChar
    }

    if (-not $fullPath.StartsWith($fullParent, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing recursive operation outside expected folder: $fullPath"
    }
}

function Write-UInt16LE {
    param([System.IO.BinaryWriter]$Writer, [int]$Value)
    $Writer.Write([uint16]$Value)
}

function Write-UInt32LE {
    param([System.IO.BinaryWriter]$Writer, [int]$Value)
    $Writer.Write([uint32]$Value)
}

function Get-ProjectRuntimeFiles {
    $patterns = @("*.py", "*.toml")
    $files = foreach ($pattern in $patterns) {
        Get-ChildItem -Path $ProjectRoot -Filter $pattern -File
    }
    return $files | Sort-Object Name -Unique
}

function Sync-ProjectRuntimeFiles {
    param(
        [string]$TargetRoot
    )

    $sourceFiles = @(Get-ProjectRuntimeFiles)
    $sourceNames = @{}
    foreach ($file in $sourceFiles) {
        $sourceNames[$file.Name.ToLowerInvariant()] = $true
    }

    $removed = New-Object System.Collections.Generic.List[string]
    $targetFiles = @(
        Get-ChildItem -Path $TargetRoot -Filter "*.py" -File -ErrorAction SilentlyContinue
        Get-ChildItem -Path $TargetRoot -Filter "*.toml" -File -ErrorAction SilentlyContinue
    )

    foreach ($targetFile in $targetFiles) {
        $lowerName = $targetFile.Name.ToLowerInvariant()
        if ($lowerName -eq "boot.py") {
            continue
        }
        if (-not $sourceNames.ContainsKey($lowerName)) {
            Remove-Item -LiteralPath $targetFile.FullName -Force
            $removed.Add($targetFile.Name) | Out-Null
        }
    }

    foreach ($file in $sourceFiles) {
        Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $TargetRoot $file.Name) -Force
    }

    return [pscustomobject]@{
        Synced = @($sourceFiles | ForEach-Object { $_.Name })
        Removed = @($removed)
    }
}

function Get-GifDelays {
    param(
        [System.Drawing.Image]$Image,
        [int]$FrameCount
    )

    $delays = New-Object double[] $FrameCount
    for ($i = 0; $i -lt $FrameCount; $i++) {
        $delays[$i] = 0.08
    }

    try {
        $bytes = $Image.GetPropertyItem(0x5100).Value
        for ($i = 0; $i -lt $FrameCount; $i++) {
            $offset = $i * 4
            if ($offset + 3 -ge $bytes.Length) {
                break
            }
            $centiseconds = [BitConverter]::ToInt32($bytes, $offset)
            if ($centiseconds -lt 2) {
                $centiseconds = 8
            }
            $delays[$i] = [Math]::Round($centiseconds / 100.0, 3)
        }
    }
    catch {
        # Keep the default delay when the GIF has no frame delay metadata.
    }

    return $delays
}

function Get-DrawPlan {
    param(
        [int]$SourceWidth,
        [int]$SourceHeight,
        [int]$TargetWidth,
        [int]$TargetHeight,
        [string]$FitMode
    )

    if ($FitMode -eq "Stretch") {
        return [pscustomobject]@{
            Source = New-Object System.Drawing.Rectangle 0, 0, $SourceWidth, $SourceHeight
            Dest = New-Object System.Drawing.Rectangle 0, 0, $TargetWidth, $TargetHeight
        }
    }

    $sourceAspect = $SourceWidth / $SourceHeight
    $targetAspect = $TargetWidth / $TargetHeight

    if ($FitMode -eq "Crop") {
        if ($sourceAspect -gt $targetAspect) {
            $cropWidth = [int][Math]::Round($SourceHeight * $targetAspect)
            $cropX = [int][Math]::Floor(($SourceWidth - $cropWidth) / 2)
            $source = New-Object System.Drawing.Rectangle $cropX, 0, $cropWidth, $SourceHeight
        }
        else {
            $cropHeight = [int][Math]::Round($SourceWidth / $targetAspect)
            $cropY = [int][Math]::Floor(($SourceHeight - $cropHeight) / 2)
            $source = New-Object System.Drawing.Rectangle 0, $cropY, $SourceWidth, $cropHeight
        }
        $dest = New-Object System.Drawing.Rectangle 0, 0, $TargetWidth, $TargetHeight
    }
    else {
        if ($sourceAspect -gt $targetAspect) {
            $drawWidth = $TargetWidth
            $drawHeight = [int][Math]::Round($TargetWidth / $sourceAspect)
        }
        else {
            $drawHeight = $TargetHeight
            $drawWidth = [int][Math]::Round($TargetHeight * $sourceAspect)
        }
        $drawX = [int][Math]::Floor(($TargetWidth - $drawWidth) / 2)
        $drawY = [int][Math]::Floor(($TargetHeight - $drawHeight) / 2)
        $source = New-Object System.Drawing.Rectangle 0, 0, $SourceWidth, $SourceHeight
        $dest = New-Object System.Drawing.Rectangle $drawX, $drawY, $drawWidth, $drawHeight
    }

    return [pscustomobject]@{
        Source = $source
        Dest = $dest
    }
}

function Save-Rgb888Bmp {
    param(
        [System.Drawing.Bitmap]$Bitmap,
        [string]$Path
    )

    $width = $Bitmap.Width
    $height = $Bitmap.Height
    $bytesPerPixel = 3
    $rowSize = [int]([Math]::Ceiling(($width * $bytesPerPixel) / 4.0) * 4)
    $pixelBytes = $rowSize * $height
    $offset = 14 + 40
    $fileSize = $offset + $pixelBytes

    $fs = [System.IO.File]::Create($Path)
    $writer = New-Object System.IO.BinaryWriter $fs

    try {
        $writer.Write([byte][char]"B")
        $writer.Write([byte][char]"M")
        Write-UInt32LE $writer $fileSize
        Write-UInt16LE $writer 0
        Write-UInt16LE $writer 0
        Write-UInt32LE $writer $offset

        Write-UInt32LE $writer 40
        $writer.Write([int32]$width)
        $writer.Write([int32]$height)
        Write-UInt16LE $writer 1
        Write-UInt16LE $writer 24
        Write-UInt32LE $writer 0
        Write-UInt32LE $writer $pixelBytes
        $writer.Write([int32]2835)
        $writer.Write([int32]2835)
        Write-UInt32LE $writer 0
        Write-UInt32LE $writer 0

        $rect = New-Object System.Drawing.Rectangle 0, 0, $width, $height
        $data = $Bitmap.LockBits(
            $rect,
            [System.Drawing.Imaging.ImageLockMode]::ReadOnly,
            [System.Drawing.Imaging.PixelFormat]::Format24bppRgb
        )

        try {
            $sourceBytes = New-Object byte[] ([Math]::Abs($data.Stride) * $height)
            [System.Runtime.InteropServices.Marshal]::Copy(
                $data.Scan0,
                $sourceBytes,
                0,
                $sourceBytes.Length
            )

            $padding = New-Object byte[] ($rowSize - ($width * $bytesPerPixel))
            for ($y = $height - 1; $y -ge 0; $y--) {
                $sourceRow = $y * $data.Stride
                for ($x = 0; $x -lt $width; $x++) {
                    $sourceIndex = $sourceRow + ($x * 3)
                    $writer.Write([byte]$sourceBytes[$sourceIndex])
                    $writer.Write([byte]$sourceBytes[$sourceIndex + 1])
                    $writer.Write([byte]$sourceBytes[$sourceIndex + 2])
                }
                if ($padding.Length -gt 0) {
                    $writer.Write($padding)
                }
            }
        }
        finally {
            $Bitmap.UnlockBits($data)
        }
    }
    finally {
        $writer.Dispose()
        $fs.Dispose()
    }
}

function Convert-GifToSheet {
    param(
        [string]$InputPath,
        [string]$OutputDir,
        [int]$TargetWidth,
        [int]$TargetHeight,
        [string]$FitMode,
        [int]$Limit
    )

    Add-Type -AssemblyName System.Drawing

    if (Test-Path $OutputDir) {
        Assert-SafeChildPath -Path $OutputDir -Parent $BuildDir
        Remove-Item -LiteralPath $OutputDir -Recurse -Force
    }
    New-Item -ItemType Directory -Path $OutputDir | Out-Null

    $image = [System.Drawing.Image]::FromFile($InputPath)

    try {
        $dimension = New-Object System.Drawing.Imaging.FrameDimension $image.FrameDimensionsList[0]
        $frameCount = $image.GetFrameCount($dimension)
        if ($Limit -gt 0 -and $Limit -lt $frameCount) {
            $frameCount = $Limit
        }

        $delays = Get-GifDelays -Image $image -FrameCount $frameCount
        $drawPlan = Get-DrawPlan `
            -SourceWidth $image.Width `
            -SourceHeight $image.Height `
            -TargetWidth $TargetWidth `
            -TargetHeight $TargetHeight `
            -FitMode $FitMode

        $manifestLines = New-Object System.Collections.Generic.List[string]
        $sheet = New-Object System.Drawing.Bitmap `
            $TargetWidth,
            ($TargetHeight * $frameCount),
            ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
        $graphics = [System.Drawing.Graphics]::FromImage($sheet)

        try {
            $graphics.Clear([System.Drawing.Color]::Black)
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

            for ($i = 0; $i -lt $frameCount; $i++) {
                [void]$image.SelectActiveFrame($dimension, $i)

                $dest = New-Object System.Drawing.Rectangle `
                    $drawPlan.Dest.X,
                    ($drawPlan.Dest.Y + ($i * $TargetHeight)),
                    $drawPlan.Dest.Width,
                    $drawPlan.Dest.Height

                $graphics.DrawImage(
                    $image,
                    $dest,
                    $drawPlan.Source,
                    [System.Drawing.GraphicsUnit]::Pixel
                )

                $manifestLines.Add(("{0},{1}" -f $i, $delays[$i].ToString("0.###", [System.Globalization.CultureInfo]::InvariantCulture)))
            }

            Save-Rgb888Bmp -Bitmap $sheet -Path (Join-Path $OutputDir "animation.bmp")
            Set-Content -Path (Join-Path $OutputDir "manifest.txt") -Value $manifestLines -Encoding ASCII
        }
        finally {
            $graphics.Dispose()
            $sheet.Dispose()
        }

        return $frameCount
    }
    finally {
        $image.Dispose()
    }
}

if (-not (Test-Path (Join-Path $ProjectRoot "code.py"))) {
    throw "Missing Pico runtime entrypoint: $(Join-Path $ProjectRoot "code.py")"
}

if (-not (Test-Path $TextLibSource)) {
    throw "Missing Adafruit text library source: $TextLibSource"
}

if (-not (Test-Path $RequestsLibSource)) {
    throw "Missing Adafruit requests library source: $RequestsLibSource"
}

New-Item -ItemType Directory -Path $BuildDir -Force | Out-Null

if (-not $SkipConvert) {
    $count = Convert-GifToSheet `
        -InputPath $GifPath `
        -OutputDir $FrameDir `
        -TargetWidth $Width `
        -TargetHeight $Height `
        -FitMode $Fit `
        -Limit $MaxFrames
    Write-Host "Converted $count frame(s) from $GifPath"
}

if ($NoCopy) {
    Write-Host "Build complete: $FrameDir"
    return
}

if (-not (Test-Path $Drive)) {
    throw "Drive $Drive was not found. Connect the Pico while CircuitPython is mounted, or pass -Drive E:"
}

$ResolvedDrive = (Resolve-Path $Drive).Path
$DriveRoot = [System.IO.Path]::GetPathRoot($ResolvedDrive)
$TargetFrameDir = Join-Path $DriveRoot "gif_frames"
$TargetLibDir = Join-Path $DriveRoot "lib"
$TargetTextLibDir = Join-Path $TargetLibDir "adafruit_display_text"
$TargetRequestsLib = Join-Path $TargetLibDir "adafruit_requests.mpy"
$StaleTextPath = Join-Path $DriveRoot "text.txt"

$syncResult = Sync-ProjectRuntimeFiles -TargetRoot $DriveRoot
if (Test-Path $StaleTextPath) {
    Remove-Item -LiteralPath $StaleTextPath -Force
}

if (Test-Path $TargetFrameDir) {
    Assert-SafeChildPath -Path $TargetFrameDir -Parent $DriveRoot
    if ((Split-Path -Leaf $TargetFrameDir) -ne "gif_frames") {
        throw "Refusing to remove unexpected target folder: $TargetFrameDir"
    }
    Remove-Item -LiteralPath $TargetFrameDir -Recurse -Force
}
New-Item -ItemType Directory -Path $TargetFrameDir | Out-Null
Copy-Item -Path (Join-Path $FrameDir "*") -Destination $TargetFrameDir -Force

New-Item -ItemType Directory -Path $TargetLibDir -Force | Out-Null
if (Test-Path $TargetTextLibDir) {
    Assert-SafeChildPath -Path $TargetTextLibDir -Parent $TargetLibDir
    if ((Split-Path -Leaf $TargetTextLibDir) -ne "adafruit_display_text") {
        throw "Refusing to remove unexpected library folder: $TargetTextLibDir"
    }
    Remove-Item -LiteralPath $TargetTextLibDir -Recurse -Force
}
Copy-Item -LiteralPath $TextLibSource -Destination $TargetTextLibDir -Recurse -Force
Copy-Item -LiteralPath $RequestsLibSource -Destination $TargetRequestsLib -Force

Write-Host "Copied only required runtime files:"
Write-Host "  Synced project files:"
foreach ($name in $syncResult.Synced) {
    Write-Host "    $(Join-Path $DriveRoot $name)"
}
if ($syncResult.Removed.Count -gt 0) {
    Write-Host "  Removed stale project files:"
    foreach ($name in $syncResult.Removed) {
        Write-Host "    $(Join-Path $DriveRoot $name)"
    }
}
else {
    Write-Host "  Removed stale project files: none"
}
Write-Host "  $TargetFrameDir"
Write-Host "  $TargetTextLibDir"
Write-Host "  $TargetRequestsLib"
