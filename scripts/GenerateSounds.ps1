# Optional developer tool. Use the two edited Frankfurt preview WAVs and
# FFmpeg with libvorbis. Each level is encoded directly from the source WAV.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WavDirectory,
    [string]$Ffmpeg = 'ffmpeg',
    [string]$OutputDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) 'DockOClock/Media'),
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$encoder = Get-Command -Name $Ffmpeg -CommandType Application | Select-Object -First 1 -ExpandProperty Source
$source = (Resolve-Path -LiteralPath $WavDirectory).ProviderPath
$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$opening = Join-Path $source 'Frankfurt-Opening.wav'
$change = Join-Path $source 'Frankfurt-Change.wav'
foreach ($wav in $opening, $change) {
    if (-not (Test-Path -LiteralPath $wav -PathType Leaf)) { throw "Missing preview WAV $wav" }
}

# Check the whole batch for collisions before writing the first file.
$jobs = foreach ($clip in 'Opening', 'Change', 'Tick') {
    $wav = if ($clip -eq 'Change') { $change } else { $opening }
    foreach ($step in 0..13) {
        $db = 3 * $step
        # Preserve the original filenames for the three distance levels.
        $suffix = switch ($db) {
            0  { '' }
            6  { 'Mid' }
            12 { 'Far' }
            default { $db.ToString('00') }
        }
        $file = Join-Path $output "$clip$suffix.ogg"
        if (-not $Force -and (Test-Path -LiteralPath $file)) {
            throw "File already exists at $file. Choose another -OutputDirectory or specify -Force to overwrite."
        }
        $filters = @()
        if ($clip -eq 'Tick') {
            $filters += 'atrim=start=2.728:duration=0.161', 'asetpts=PTS-STARTPTS',
                'afade=t=in:st=0:d=0.017', 'afade=t=out:st=0.052:d=0.109', 'volume=0.48'
        }
        if ($db) { $filters += "volume=-${db}dB" }
        [pscustomobject]@{ Clip = $clip; Source = $wav; File = $file; Filter = $filters -join ',' }
    }
}

[void][System.IO.Directory]::CreateDirectory($output)
$writeMode = if ($Force) { '-y' } else { '-n' }
$comment = 'Preview clip from the supplied Frankfurt Airport split-flap recording. Trimmed, low frequencies reduced, channels balanced and fades added.'
foreach ($job in $jobs) {
    $options = @('-nostdin', '-v', 'error', $writeMode, '-i', $job.Source, '-map_metadata', '-1')
    if ($job.Filter) { $options += '-af', $job.Filter }
    $options += '-metadata', 'artist=Iain McCurdy', '-metadata', "comment=$comment",
        '-metadata', "title=Frankfurt Airport - $($job.Clip)",
        '-ac', '2', '-ar', '32000', '-c:a', 'libvorbis', '-q:a', '7', '-f', 'ogg', $job.File
    & $encoder @options
    if ($LASTEXITCODE -ne 0) { throw "FFmpeg failed on $($job.File) with exit code $LASTEXITCODE" }
}
Write-Output "Generated $($jobs.Count) clips in $output"
