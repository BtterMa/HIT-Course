$ErrorActionPreference = 'Stop'
$vivadoBin = 'C:\Xilinx\Vivado\2019.2\bin'
Push-Location -LiteralPath $PSScriptRoot
try {
    & "$vivadoBin\xvlog.bat" --sv ../cpu_lab3/cache.v tb_cache.sv
    if ($LASTEXITCODE -ne 0) { throw 'xvlog failed' }
    & "$vivadoBin\xelab.bat" tb_cache -s lab3_unit -debug typical -timescale 1ns/1ps
    if ($LASTEXITCODE -ne 0) { throw 'xelab failed' }
    & "$vivadoBin\xsim.bat" lab3_unit -runall -log results/unit.log
    if ($LASTEXITCODE -ne 0 -or !(Select-String -LiteralPath results/unit.log -Pattern 'ALL TESTS PASSED' -Quiet)) {
        throw 'Unit simulation failed; see results/unit.log'
    }
} finally { Pop-Location }
