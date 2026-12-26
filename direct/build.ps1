$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$src = "$root\.tools\ehmo-imsg"
$out = "$root\dist\direct"
$oldProtoc = $env:PROTOC
if (!(Test-Path $src)) {
    git.exe clone --config core.autocrlf=false --quiet --depth 1 --branch v0.1.1 https://github.com/ehmo/imsg.git $src
    if ($LASTEXITCODE) { throw 'Could not download ehmo/imsg' }
}
if ((git.exe -C $src rev-parse HEAD) -ne '0237ff11eda6a3beee769108c93f91bb7b6a79e1') { throw 'Unexpected imsg revision' }
git.exe -C $src diff --quiet HEAD
if ($LASTEXITCODE) { throw 'Expected an unmodified ehmo/imsg v0.1.1 checkout' }

# Reuse the upstream CLI's profile and connection helpers without exposing its interactive commands.
$cli = [IO.File]::ReadAllText("$src\src\bin\imsg.rs").Replace('fn main() {', 'fn upstream_main() {')
$driver = [IO.File]::ReadAllText("$PSScriptRoot\driver.rs")
$attrs = '#![windows_subsystem = "windows"] #![allow(dead_code)]'
[IO.File]::WriteAllText("$src\src\bin\openimsg-direct.rs", "$attrs`n$cli`n$driver")
git.exe -C $src apply "$PSScriptRoot\win-store.patch"
if ($LASTEXITCODE) { throw 'Could not apply atomic Windows store writes' }
try {
    if (Test-Path "$root\.tools\protoc\bin\protoc.exe") { $env:PROTOC = "$root\.tools\protoc\bin\protoc.exe" }
    cargo.exe build --quiet --release --locked --manifest-path "$src\Cargo.toml" --target-dir "$src\target" --bin openimsg-direct
    if ($LASTEXITCODE) { throw 'Could not build the imsg driver' }
} finally {
    $env:PROTOC = $oldProtoc
    git.exe -C $src apply -R "$PSScriptRoot\win-store.patch"
    if ($LASTEXITCODE) { throw 'Could not restore the source checkout' }
}
$null = New-Item -ItemType Directory -Force "$out\sample"
Copy-Item "$src\target\release\openimsg-direct.exe","$src\LICENSE","$src\NOTICE" $out
Copy-Item "$PSScriptRoot\sample.json" "$out\sample\store.json"
