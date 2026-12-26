# .\build.ps1 [task]
#   setup              Download the pinned Blood compiler and protoc into .tools.
#   build              Build dist\openimsg.exe (default). `dev` skips optimizations.
#   check, lint, test  Run Blood's checks on the client.
#   direct             Test the Direct helper and build it into dist\direct.
#   package            Zip both into dist\openimsg-windows-x64.zip.
param([ValidateSet('build', 'dev', 'setup', 'check', 'lint', 'test', 'direct', 'package')][string]$Task = 'build')
$ErrorActionPreference = 'Stop'
$dist = "$PSScriptRoot\dist"
$obj = "$dist\obj"
$old = $env:PATH, $env:BLOOD_CC, $env:LIB, $env:LINK, $env:PROTOC, $env:BLOOD_CPU
Push-Location $PSScriptRoot
try {
    if ($Task -eq 'setup') {
        foreach ($tool in @(
                @('blood', 'https://github.com/anomalyco/blood/releases/download/v0.0.23/blood-0.0.23-windows-x86_64.zip', '5db3eb5c56217271f373b0000e5e6f8943a2eb22bf043af9d9da8aa95a2869dc'),
                @('protoc', 'https://github.com/protocolbuffers/protobuf/releases/download/v37.1/protoc-37.1-win64.zip', '45c8ba4bd45cee831504da9a1bd410e5c50e3a48bf658553de5586071e7640c0'))) {
            $name, $url, $sha256 = $tool
            if (Test-Path ".tools\$name") { continue }
            $zip = New-TemporaryFile
            try {
                Invoke-WebRequest $url -OutFile $zip
                if ((Get-FileHash $zip).Hash -ne $sha256) { throw "The $name download does not match its checksum" }
                $null = New-Item ".tools\$name" -ItemType Directory -Force
                tar.exe -xf $zip -C ".tools\$name"
                if ($LASTEXITCODE) { throw "Could not extract $name" }
            } finally { Remove-Item $zip }
        }
        return
    }
    if ($Task -eq 'direct') {
        if (Test-Path .tools\protoc\bin\protoc.exe) { $env:PROTOC = "$PSScriptRoot\.tools\protoc\bin\protoc.exe" }
        Set-Location direct
        cargo.exe test --release --locked
        if ($LASTEXITCODE) { throw 'The Direct helper failed its tests' }
        cargo.exe build --release --locked
        if ($LASTEXITCODE) { throw 'Could not build the Direct helper' }
        $null = New-Item "$dist\direct" -ItemType Directory -Force
        Copy-Item target\release\openimsg-direct.exe, LICENSE, NOTICE, sample "$dist\direct" -Recurse -Force
        return
    }
    if ($Task -eq 'package') {
        foreach ($exe in 'dist\openimsg.exe', 'dist\direct\openimsg-direct.exe') {
            if (Select-String $exe -Pattern 'VCRUNTIME140' -Quiet) { throw "$exe would not start on a PC without the Visual C++ runtime" }
        }
        Copy-Item LICENSE $dist
        tar.exe -a -cf dist\openimsg-windows-x64.zip -C dist openimsg.exe LICENSE direct
        if ($LASTEXITCODE) { throw 'Could not create the ZIP' }
        return
    }

    $env:PATH = "$PSScriptRoot\.tools\blood\bin;$PSScriptRoot\.tools\llvm;$env:PATH"
    if (Test-Path .tools\llvm\clang.exe) { $env:BLOOD_CC = "$PSScriptRoot\.tools\llvm\clang.exe" }
    $env:BLOOD_CPU = 'x86-64' # Blood's default needs AVX2, which many budget PCs lack.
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
    $env:PATH, $env:BLOOD_CC, $env:LIB, $env:LINK, $env:PROTOC, $env:BLOOD_CPU = $old
    Pop-Location
}
