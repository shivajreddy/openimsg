# .\build.ps1 [task]
#   build              Build dist\openimsg.exe (default). `dev` skips optimizations.
#   check, lint, test  Run Blood's checks on the client.
#   direct             Build the Direct helper into dist\direct.
#   package            Zip both into dist\openimsg-windows-x64.zip.
param([ValidateSet('build', 'dev', 'check', 'lint', 'test', 'direct', 'package')][string]$Task = 'build')
$ErrorActionPreference = 'Stop'
$dist = "$PSScriptRoot\dist"
$obj = "$dist\obj"
$old = $env:PATH, $env:BLOOD_CC, $env:LIB, $env:LINK, $env:PROTOC
Push-Location $PSScriptRoot
try {
    if ($Task -eq 'direct') {
        if (Test-Path .tools\protoc\bin\protoc.exe) { $env:PROTOC = "$PSScriptRoot\.tools\protoc\bin\protoc.exe" }
        Set-Location direct
        cargo.exe build --release --locked
        if ($LASTEXITCODE) { throw 'Could not build the Direct helper' }
        $null = New-Item "$dist\direct" -ItemType Directory -Force
        Copy-Item target\release\openimsg-direct.exe, LICENSE, NOTICE, sample "$dist\direct" -Recurse -Force
        return
    }
    if ($Task -eq 'package') {
        Copy-Item LICENSE $dist
        tar.exe -a -cf dist\openimsg-windows-x64.zip -C dist openimsg.exe LICENSE direct
        if ($LASTEXITCODE) { throw 'Could not create the ZIP' }
        return
    }

    $env:PATH = "$PSScriptRoot\.tools\blood\bin;$PSScriptRoot\.tools\llvm;$env:PATH"
    if (Test-Path .tools\llvm\clang.exe) { $env:BLOOD_CC = "$PSScriptRoot\.tools\llvm\clang.exe" }
    if (!$env:LIB) {
        $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
        $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        $vc = Get-ChildItem "$vs\VC\Tools\MSVC" -Directory | Sort-Object Name -Descending | Select-Object -First 1
        $sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\Lib" -Directory | Sort-Object Name -Descending | Select-Object -First 1
        $env:LIB = "$vc\lib\x64;$sdk\ucrt\x64;$sdk\um\x64"
    }
    if ($Task -in 'build', 'dev') {
        $null = New-Item $obj -ItemType Directory -Force
        # Blood links vcruntime.lib, whose DLL a clean Windows install lacks. Put the static version first in line.
        $static = $env:LIB -split ';' | Where-Object { $_ -and (Test-Path "$_\libvcruntime.lib") } | Select-Object -First 1
        if (!$static) { throw 'Install the Visual Studio C++ build tools.' }
        Copy-Item "$static\libvcruntime.lib" "$obj\vcruntime.lib"
        $env:LIB = "$obj;$env:LIB"
        $rc = (Get-Command rc.exe -ErrorAction SilentlyContinue).Source
        if (!$rc) {
            $rc = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\rc.exe" | Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
        }
        if (!$rc) { throw 'Install the Windows SDK to embed the openimsg icon.' }
        & $rc /nologo /i assets /fo "$obj\openimsg.res" assets\openimsg.rc
        if ($LASTEXITCODE) { throw 'Windows resource compilation failed' }
        # lld-link keeps the first VERSIONINFO and warns about the one Blood adds.
        $env:LINK = "$($old[3]) /force:multipleres `"$obj\openimsg.res`""
    }
    Set-Location client
    switch ($Task) {
        'build' { blood.exe build --release -o ../dist/openimsg.exe }
        'dev' { blood.exe build --dev -o ../dist/openimsg.exe }
        default { blood.exe $Task }
    }
    if ($LASTEXITCODE) { throw "Blood $Task failed" }
} finally {
    $env:PATH, $env:BLOOD_CC, $env:LIB, $env:LINK, $env:PROTOC = $old
    Pop-Location
}
