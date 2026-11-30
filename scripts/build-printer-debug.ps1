$ErrorActionPreference = 'Stop'
$projectDirectory = Split-Path $PSScriptRoot -Parent
$previousOptions = $env:JAVA_TOOL_OPTIONS
# JBR 25 may fail to connect its temporary Unix-domain socket on this host.
# Use a short per-user directory; do not alter global Java/Flutter configuration.
$socketDirectory = Join-Path $env:USERPROFILE '.cache/nayroy-java-tmp'
New-Item -ItemType Directory -Force -Path $socketDirectory | Out-Null
try {
    $env:JAVA_TOOL_OPTIONS = "$previousOptions -Djdk.net.unixdomain.tmpdir=$socketDirectory".Trim()
    Push-Location $projectDirectory
    try {
        flutter build apk --debug
        if ($LASTEXITCODE -ne 0) { throw "Android build failed ($LASTEXITCODE)" }
    } finally { Pop-Location }
} finally { $env:JAVA_TOOL_OPTIONS = $previousOptions }
