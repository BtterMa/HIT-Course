param([switch]$Baseline)
$ErrorActionPreference = 'Stop'
$taskDir = $PSScriptRoot
$vivadoBin = 'C:\Xilinx\Vivado\2019.2\bin'
Push-Location -LiteralPath $taskDir
try {
    $sources = Get-ChildItem -LiteralPath '../cpu_lab2' -Filter '*.v' | ForEach-Object { $_.FullName }
    $snapshot = if ($Baseline) { 'lab2_baseline' } else { 'lab2_prediction' }
    $argsList = @('--sv', '-i', '../cpu_lab2', '-i', '.')
    if ($Baseline) { $argsList += @('-d', 'DISABLE_BP') }
    & "$vivadoBin\xvlog.bat" @argsList @sources 'tb_lab2.sv'
    if ($LASTEXITCODE -ne 0) { throw 'xvlog failed' }
    & "$vivadoBin\xelab.bat" 'tb_lab2' '-s' $snapshot '-debug' 'typical' '-timescale' '1ns/1ps'
    if ($LASTEXITCODE -ne 0) { throw 'xelab failed' }
    & "$vivadoBin\xsim.bat" $snapshot '-runall' '-log' "results/$snapshot.log"
    if ($LASTEXITCODE -ne 0) { throw 'xsim failed' }
    if (!(Select-String -LiteralPath "results/$snapshot.log" -Pattern 'ALL TESTS PASSED' -Quiet)) {
        throw 'Simulation did not pass; see result log'
    }
    Copy-Item -LiteralPath 'results/current.csv' -Destination "results/$snapshot.csv"
} finally { Pop-Location }
