# Assembles the Windows app as it will be installed (plan R2):
#   build\windows\stage\Miarina Media\
#     miarina-media.exe (renamed as in 0.1.x), Flutter and plugin DLLs, data\
#     libmpv-2.dll        pinned, newer build (replaces media_kit's 2023 one)
#     msvcp140.dll, vcruntime140.dll, vcruntime140_1.dll  (Visual C++ runtime)
#     tools\              yt-dlp, FFmpeg, QuickJS-NG (pinned, as 0.1.x)
#     tools\*.txt         licence texts and notices
#     miarina-browser-bridge.exe, browser-extension\   Chrome/Edge extension
#
# Usage (from apps\flutter_client), with the pubspec version, e.g. 0.2.0:
#   flutter build windows --release --dart-define=MM_VERSION=0.2.0
#   powershell -File tool\stage_windows.ps1
# The release build must not point at a scratch folder (no MM_DATA_DIR) and
# must carry its version: without MM_VERSION, About says "development build"
# and the in-app updates are off.
param(
  [string]$Release = "build\windows\x64\runner\Release",
  [string]$Out = "build\windows\stage\Miarina Media",
  [string]$Cache = "build\tools-cache"
)
$ErrorActionPreference = 'Stop'
$client = Split-Path $PSScriptRoot -Parent
$repo = Resolve-Path (Join-Path $client '..\..')
Set-Location $client

if (-not (Test-Path "$Release\miarina_media.exe")) { throw "No release build in $Release" }
# A scratch build reads MM_DATA_DIR and must never be shipped.
$exeText = [IO.File]::ReadAllText((Resolve-Path "$Release\data\app.so"), [Text.Encoding]::ASCII)
if ($exeText.Contains('scratchpad')) { throw 'This build points at a scratch data folder; rebuild without MM_DATA_DIR' }
$semver = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+').Matches[0].Groups[1].Value
if (-not $exeText.Contains($semver)) { throw "This build does not carry its version; rebuild with --dart-define=MM_VERSION=$semver" }

# 1. Pinned tools and libmpv (download-engine fetch_tools, checked digests).
Push-Location $repo
cargo run -q -p download-engine --example fetch_tools -- (Join-Path $client $Cache) --flutter
if ($LASTEXITCODE -ne 0) { throw 'fetch_tools failed' }
Pop-Location

# 2. The app files.
if (Test-Path $Out) { Remove-Item -Recurse -Force $Out }
New-Item -ItemType Directory -Force $Out | Out-Null
Get-ChildItem $Release -Exclude tools | Copy-Item -Destination $Out -Recurse
# The 0.1.x executable name: shortcuts, taskbar pins and "Open with" keep
# working after the update.
Rename-Item "$Out\miarina_media.exe" 'miarina-media.exe'

# File type icons (piste C) used by "Ouvrir avec" (associations.nsh).
Copy-Item "windows\installer\file-audio.ico", "windows\installer\file-video.ico" $Out -Force

# 3. libmpv: the pinned build replaces media_kit's.
$mpv = Get-ChildItem "$Cache\libmpv\*\libmpv-2.dll" | Select-Object -First 1
if (-not $mpv) { throw 'libmpv missing' }
Copy-Item $mpv.FullName "$Out\libmpv-2.dll" -Force

# 4. Visual C++ runtime, app-local (Microsoft "Distributable Code").
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -property installationPath
$crt = Get-ChildItem -Directory "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC14*.CRT" |
  Sort-Object FullName -Descending | Select-Object -First 1
if (-not $crt) { throw 'Visual C++ redistributable folder not found' }
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  Copy-Item (Join-Path $crt.FullName $dll) $Out -Force
}

# 5. Tools and their notices.
New-Item -ItemType Directory -Force "$Out\tools" | Out-Null
foreach ($id in 'yt-dlp', 'ffmpeg', 'quickjs') {
  Copy-Item "$Cache\$id" "$Out\tools\$id" -Recurse
}
$res = 'windows\notices'
foreach ($f in 'LGPL-3.0.txt', 'GPL-3.0.txt', 'QuickJS-NG-LICENSE.txt', 'MDM-NOTICE.txt') {
  Copy-Item (Join-Path $res $f) "$Out\tools\$f"
}
$version = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value
(Get-Content -Raw -Encoding utf8 'windows\notices\THIRD-PARTY-TOOLS.txt').Replace('{VERSION}', $version) |
  Set-Content -Encoding utf8 -NoNewline "$Out\tools\THIRD-PARTY-TOOLS.txt"

# 5b. Online listening helper (decision 0013): NewPipeExtractor in a small
# Java process with a reduced runtime (jlink), 2x faster than yt-dlp per
# stream. Pinned jars, checked digests; the JDK 17 of the build machine.
$online = "$Cache\online"
New-Item -ItemType Directory -Force $online | Out-Null
$jars = @(
  @('NewPipeExtractor-v0.27.0.jar', 'https://jitpack.io/com/github/TeamNewPipe/NewPipeExtractor/v0.27.0/NewPipeExtractor-v0.27.0.jar', '5eb05f7eff5cef8908491d1b8e23f5eadd460e8a7a7e4af289f1352829b98f75'),
  @('nanojson-e9d656d.jar', 'https://jitpack.io/com/github/TeamNewPipe/nanojson/e9d656ddb49a412a5a0a5d5ef20ca7ef09549996/nanojson-e9d656ddb49a412a5a0a5d5ef20ca7ef09549996.jar', 'd495881a322b3c72e5d43284afd7d7021520028ca8b7c6ba861e3fd8d90614d5'),
  @('jsoup-1.23.2.jar', 'https://repo1.maven.org/maven2/org/jsoup/jsoup/1.23.2/jsoup-1.23.2.jar', 'e9d8c856856680427f096d156f02a414289985c930998fcb519ce5be39b42003'),
  @('rhino-1.8.1.jar', 'https://repo1.maven.org/maven2/org/mozilla/rhino/1.8.1/rhino-1.8.1.jar', '98a06d42bdd69da15bf9c2a7812b4cfe648ca9e64fe8baaeb502a32b0ed2c8ac'),
  @('rhino-engine-1.8.1.jar', 'https://repo1.maven.org/maven2/org/mozilla/rhino-engine/1.8.1/rhino-engine-1.8.1.jar', 'ff38ad60aa32a23942f60242a433a2583a5407841745510754a43e0e61dd95cf'),
  @('protobuf-javalite-4.36.2.jar', 'https://repo1.maven.org/maven2/com/google/protobuf/protobuf-javalite/4.36.2/protobuf-javalite-4.36.2.jar', '8f4f93d08cb37130ecb0bc69d376d7d27c36ff04ddb1bb27430b06caa9fa062e'),
  @('jsr305-3.0.2.jar', 'https://repo1.maven.org/maven2/com/google/code/findbugs/jsr305/3.0.2/jsr305-3.0.2.jar', '766ad2a0783f2687962c8ad74ceecc38a28b9f72a2d085ee438b7813e928d0c7')
)
foreach ($j in $jars) {
  $file = Join-Path $online $j[0]
  if (-not (Test-Path $file) -or (Get-FileHash $file -Algorithm SHA256).Hash -ne $j[2]) {
    Invoke-WebRequest -UseBasicParsing -Uri $j[1] -OutFile $file
  }
  if ((Get-FileHash $file -Algorithm SHA256).Hash -ne $j[2]) { throw "Bad digest for $($j[0])" }
}
$jdk = $env:JAVA_HOME
if (-not $jdk -or -not (Test-Path "$jdk\bin\jlink.exe")) {
  $jdk = (Get-ChildItem "$env:LOCALAPPDATA\Programs\Eclipse Adoptium\jdk-17*" -Directory | Select-Object -Last 1).FullName
}
if (-not $jdk -or -not (Test-Path "$jdk\bin\jlink.exe")) { throw 'JDK 17 (jlink) not found' }
$cp = ($jars | ForEach-Object { Join-Path $online $_[0] }) -join ';'
$classes = "$online\classes"
if (Test-Path $classes) { Remove-Item -Recurse -Force $classes }
& "$jdk\bin\javac.exe" --release 17 -nowarn -cp $cp -d $classes 'tool\online_helper\OnlineHelper.java'
if ($LASTEXITCODE -ne 0) { throw 'online helper build failed' }
New-Item -ItemType Directory -Force "$Out\tools\online\lib" | Out-Null
& "$jdk\bin\jar.exe" --create --file "$Out\tools\online\lib\online-helper.jar" -C $classes .
foreach ($j in $jars) { Copy-Item (Join-Path $online $j[0]) "$Out\tools\online\lib\" }
& "$jdk\bin\jlink.exe" --add-modules java.base,java.logging,java.net.http,jdk.unsupported,jdk.crypto.ec,jdk.localedata `
  --include-locales en,fr --strip-debug --no-header-files --no-man-pages --compress=2 `
  --output "$Out\tools\online\runtime"
if ($LASTEXITCODE -ne 0) { throw 'jlink failed' }
Copy-Item (Join-Path $res 'ONLINE-HELPER-NOTICE.txt') "$Out\tools\ONLINE-HELPER-NOTICE.txt"

# 6. The Chrome/Edge extension (loaded unpacked until it is in the stores)
# and its native messaging host, next to the app (EXT-01).
Push-Location $repo
cargo build -q --release -p miarina-browser-bridge
if ($LASTEXITCODE -ne 0) { throw 'browser bridge build failed' }
Pop-Location
Copy-Item (Join-Path $repo 'target\release\miarina-browser-bridge.exe') $Out
$ext = Join-Path $repo 'apps\browser-extension'
New-Item -ItemType Directory -Force "$Out\browser-extension" | Out-Null
foreach ($item in 'manifest.json', 'background.js', 'popup.html', 'popup.js', 'popup.css', '_locales', 'icons') {
  Copy-Item (Join-Path $ext $item) "$Out\browser-extension\$item" -Recurse
}

$size = (Get-ChildItem -Recurse $Out | Measure-Object Length -Sum).Sum
"Staged: $Out ({0:N1} MiB)" -f ($size / 1MB)
