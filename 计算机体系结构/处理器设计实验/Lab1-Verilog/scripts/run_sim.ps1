param(
    [Parameter(Mandatory = $true)]
    [string]$Top,

    [Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)]
    [string[]]$Sources,

    [string]$Output = "sim/$Top.vvp"
)

$ErrorActionPreference = "Stop"

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$icarusRoot = Join-Path $projectRoot ".vscode\tools\iverilog\app"
if (-not (Test-Path (Join-Path $icarusRoot "bin\iverilog.exe"))) {
    throw "Icarus Verilog not found at $icarusRoot"
}

$drive = $null
foreach ($letter in @("I", "X", "Y", "Z", "V")) {
    if (-not (Test-Path "${letter}:\")) {
        $drive = $letter
        break
    }
}
if (-not $drive) {
    throw "No free drive letter available for subst"
}

$outputFile = Join-Path $projectRoot $Output
$outputDir = Split-Path -Parent $outputFile
New-Item -ItemType Directory -Force -Path $outputDir | Out-Null

$absoluteSources = $Sources | ForEach-Object {
    if ([System.IO.Path]::IsPathRooted($_)) {
        $_
    } else {
        Join-Path $projectRoot $_
    }
}

subst "${drive}:" $icarusRoot
try {
    & "${drive}:\bin\iverilog.exe" -B "${drive}:\lib\ivl" -s $Top -o $outputFile @absoluteSources
    if ($LASTEXITCODE -ne 0) {
        throw "iverilog failed with exit code $LASTEXITCODE"
    }

    Push-Location $outputDir
    try {
        & "${drive}:\bin\vvp.exe" (Split-Path -Leaf $outputFile)
        if ($LASTEXITCODE -ne 0) {
            throw "vvp failed with exit code $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }
} finally {
    subst "${drive}:" /D
}
