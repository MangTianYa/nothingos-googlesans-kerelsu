$ErrorActionPreference = "Stop"

$ModDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$PropPath = Join-Path $ModDir "module.prop"
$VersionLine = (Get-Content $PropPath | Where-Object { $_ -match '^version=' }) | Select-Object -First 1
$Version = if ($VersionLine) { ($VersionLine -replace '^version=', '').Trim() } else { "v1.0.0" }
$OutZip = Join-Path $ModDir "nothing-google-sans-$Version.zip"

$IncludeFiles = @(
    "module.prop",
    "customize.sh",
    "patch_xml.awk",
    "common.sh",
    "boot-completed.sh",
    "service.sh",
    "action.sh",
    "OFL.txt",
    "system/fonts/Roboto-Regular.ttf",
    "system/fonts/DroidSans.ttf",
    "system/fonts/RobotoStatic-Regular.ttf"
)

if (Test-Path $OutZip) {
    Remove-Item -Force $OutZip
}

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$Fs = [System.IO.File]::Open($OutZip, [System.IO.FileMode]::CreateNew)
try {
    $Zip = New-Object System.IO.Compression.ZipArchive($Fs, [System.IO.Compression.ZipArchiveMode]::Create, $false)
    try {
        foreach ($Rel in $IncludeFiles) {
            $FullPath = Join-Path $ModDir ($Rel -replace '/', '\')
            if (-not (Test-Path $FullPath)) {
                throw "Missing required module file: $FullPath"
            }
            $EntryName = $Rel -replace '\\', '/'
            $Bytes = [System.IO.File]::ReadAllBytes($FullPath)
            if ($Rel -match '\.(sh|awk|prop|txt)$' -and ($Bytes -contains 13)) {
                throw "CRLF detected in $Rel; expected Unix LF line endings."
            }
            $Entry = $Zip.CreateEntry($EntryName, [System.IO.Compression.CompressionLevel]::Optimal)
            $Es = $Entry.Open()
            try {
                $Es.Write($Bytes, 0, $Bytes.Length)
            } finally {
                $Es.Dispose()
            }
        }
    } finally {
        $Zip.Dispose()
    }
} finally {
    $Fs.Dispose()
}

Write-Host "Built: $OutZip ($((Get-Item $OutZip).Length) bytes)"

$Verify = [System.IO.Compression.ZipFile]::OpenRead($OutZip)
try {
    $Entries = @($Verify.Entries | ForEach-Object { $_.FullName })
    $Missing = @($IncludeFiles | Where-Object { $Entries -notcontains $_ })
    $Extra = @($Entries | Where-Object { $IncludeFiles -notcontains $_ })
    if ($Missing.Count -gt 0) { throw "ZIP is missing entries: $($Missing -join ', ')" }
    if ($Extra.Count -gt 0) { throw "ZIP has unexpected entries: $($Extra -join ', ')" }
    foreach ($Rel in $IncludeFiles) {
        $Entry = $Verify.GetEntry($Rel)
        $SrcLen = (Get-Item (Join-Path $ModDir ($Rel -replace '/', '\'))).Length
        if ($Entry.Length -ne $SrcLen) { throw "Size mismatch for $Rel (zip=$($Entry.Length), source=$SrcLen)" }
    }
} finally {
    $Verify.Dispose()
}
Write-Host "Verified: $($IncludeFiles.Count) entries, sizes match source"
Write-Host "SHA256: $((Get-FileHash $OutZip -Algorithm SHA256).Hash)"
