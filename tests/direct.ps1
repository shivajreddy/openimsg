# Exercise the real driver with a disposable profile, without any Apple credentials.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$driver = "$PSScriptRoot\..\dist\direct\openimsg-direct.exe"
$dir = Join-Path ([IO.Path]::GetTempPath()) "opencode\openimsg café $([guid]::NewGuid())"
$null = New-Item -ItemType Directory $dir
try {
    $store = "$dir\store.json"
    $data = Get-Content "$PSScriptRoot\..\direct\sample\store.json" -Raw | ConvertFrom-Json -AsHashtable
    $data.messages.B.unsent = $true
    $data.sync_tokens_b64.zone = 'fixture-private-marker'
    $data | ConvertTo-Json -Depth 10 | Set-Content -Encoding utf8NoBOM $store
    $before = (Get-FileHash $store).Hash
    $calls = @(
        @{ op='preview'; profile=$dir; chat=''; text='' }
        @{ op='history'; profile=''; chat='mailto:mira@example.com'; text='' }
        @{ op='send'; profile=''; chat='mailto:mira@example.com'; text='Test only' }
    )
    # A Windows GUI executable in the final pipeline position runs asynchronously.
    $result = $calls | ForEach-Object { $_ | ConvertTo-Json -Compress } | & $driver | Out-String -Stream
    if ($LASTEXITCODE -ne 1 -or $result.Count -ne 3) { throw 'Unexpected preview result' }
    if ($result -match 'fixture-private-marker|coffee') { throw 'Leaked private or unsent data' }
    if (($result[0] | ConvertFrom-Json).chats.Count -ne 2) { throw 'Missing chats' }
    if (($result[1] | ConvertFrom-Json).messages[0].guid -ne 'A') { throw 'History is out of order' }
    if (($result[2] | ConvertFrom-Json).error -ne 'readonly') { throw 'Preview did not reject send' }
    $calls[0].op = 'connect'
    $result = $calls[0] | ConvertTo-Json -Compress | & $driver | ConvertFrom-Json
    if ($LASTEXITCODE -ne 1 -or $result.error -ne 'account') { throw 'Accepted an unauthorized profile' }
    if ((Get-FileHash $store).Hash -ne $before -or @(Get-ChildItem $dir).Count -ne 1) { throw 'Profile was modified' }
    'Passed: imsg preview, history, redaction, blocked send, missing account and unchanged profile.'
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force
}
exit 0 # The last helper call fails on purpose.
