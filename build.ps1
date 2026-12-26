param([ValidateSet('check', 'lint', 'test', 'build', 'dev')][string]$Task = 'build')
$ErrorActionPreference = 'Stop'
$oldPath, $oldCC, $oldLib, $oldLink = $env:PATH, $env:BLOOD_CC, $env:LIB, $env:LINK
Push-Location "$PSScriptRoot\client"
try {
    $env:PATH = "$PSScriptRoot\.tools\blood\bin;$PSScriptRoot\.tools\llvm;$env:PATH"
    if (Test-Path "$PSScriptRoot\.tools\llvm\clang.exe") {
        $env:BLOOD_CC = "$PSScriptRoot\.tools\llvm\clang.exe"
    }
    if (!$env:LIB) {
        $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
        $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        $vc = Get-ChildItem "$vs\VC\Tools\MSVC" -Directory | Sort-Object Name -Descending | Select-Object -First 1
        $sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\Lib" -Directory | Sort-Object Name -Descending | Select-Object -First 1
        $env:LIB = "$vc\lib\x64;$sdk\ucrt\x64;$sdk\um\x64"
    }
    if ($Task -in 'build', 'dev') {
        $null = New-Item ../dist -ItemType Directory -Force
        $rc = (Get-Command rc.exe -ErrorAction SilentlyContinue).Source
        if (!$rc) {
            $rc = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\rc.exe" | Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
        }
        if (!$rc) { throw 'Install the Windows SDK to embed the openimsg icon.' }
        $res = "$PSScriptRoot\dist\openimsg.res"
        & $rc /nologo /i "$PSScriptRoot\assets" /fo $res "$PSScriptRoot\assets\openimsg.rc"
        if ($LASTEXITCODE) { throw 'Windows resource compilation failed' }
        # lld-link keeps the first VERSIONINFO; Blood 0.0.23 also supplies its own.
        $env:LINK = "$oldLink /force:multipleres `"$res`""
        $mode = if ($Task -eq 'dev') { '--dev' } else { '--release' }
        blood.exe build $mode -o ../dist/openimsg.exe
    } else {
        blood.exe $Task
    }
    if ($LASTEXITCODE) { throw "Blood $Task failed" }
} finally {
    $env:PATH, $env:BLOOD_CC, $env:LIB, $env:LINK = $oldPath, $oldCC, $oldLib, $oldLink
    Pop-Location
}
