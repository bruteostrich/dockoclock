[CmdletBinding()]
param([string]$ClientExe)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$addon = Join-Path $root 'DockOClock'
$toc = Get-Content -LiteralPath (Join-Path $addon 'DockOClock.toc') -Encoding UTF8
$interfaces = [ordered]@{ '1.60.1' = 16001; '1.60.2' = 16002 }
$expected = '## Interface: ' + ($interfaces.Values -join ', ')
$headers = @($toc -match '^##\s*Interface:')
if ($headers.Count -ne 1 -or $headers[0] -cne $expected) { throw "Expected $expected" }

if (-not $ClientExe -and ${env:ProgramFiles(x86)}) {
    $usual = Join-Path ${env:ProgramFiles(x86)} 'World of Warcraft\_forever_\Wow.exe'
    if (Test-Path -LiteralPath $usual -PathType Leaf) { $ClientExe = $usual }
}
if ($ClientExe) {
    $version = (Get-Item -LiteralPath $ClientExe).VersionInfo.FileVersion
    if ($version -notmatch '^(\d+\.\d+\.\d+)(?:\.\d+)?$' -or -not $interfaces.Contains($Matches[1])) {
        throw "Review client version $version before packaging"
    }
    Write-Output "Checked Forever client $version against interface $($interfaces[$Matches[1]])"
} else {
    Write-Warning 'No local Forever client found. Verify the target build before installing.'
}

# Build from the TOC allowlist to exclude tests, dependencies, and working files.
$files = [ordered]@{
    'DockOClock.toc' = Join-Path $addon 'DockOClock.toc'
    'COPYING.txt' = Join-Path $addon 'COPYING.txt'
    'NauticusLicense.txt' = Join-Path $addon 'NauticusLicense.txt'
    'README.md' = Join-Path $root 'README.md'
}
foreach ($line in $toc) {
    if (-not $line -or $line.StartsWith('#')) { continue }
    if ($line -cnotmatch '^[a-zA-Z0-9_]+\.lua$' -or $files.Contains($line)) {
        throw "Unexpected or duplicate TOC entry $line"
    }
    $files[$line] = Join-Path $addon $line
}
if ($files.Count -le 4) { throw 'No Lua modules in TOC' }
foreach ($name in 'Cabinet.tga', 'Flaps.tga') {
    $files["Media/$name"] = Join-Path $addon "Media/$name"
}
foreach ($clip in 'Opening', 'Change', 'Tick') {
    foreach ($level in '', '03', 'Mid', '09', 'Far', '15', '18', '21', '24', '27', '30', '33', '36', '39') {
        $name = "Media/$clip$level.ogg"
        $files[$name] = Join-Path $addon $name
    }
}

Add-Type -AssemblyName System.IO.Compression
$output = Join-Path $root 'DockOClock.zip'
$buffer = [System.IO.MemoryStream]::new()
try {
    $archive = [System.IO.Compression.ZipArchive]::new($buffer, 'Create', $true)
    try {
        foreach ($file in $files.Keys) {
            $bytes = [System.IO.File]::ReadAllBytes($files[$file])
            $entry = $archive.CreateEntry("DockOClock/$file")
            $stream = $entry.Open()
            try { $stream.Write($bytes, 0, $bytes.Length) }
            finally { $stream.Dispose() }
        }
    } finally { $archive.Dispose() }
    [System.IO.File]::WriteAllBytes($output, $buffer.ToArray())
} finally { $buffer.Dispose() }
Write-Output "Packaged $($files.Count) files in $output"
