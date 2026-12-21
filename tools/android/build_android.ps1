param([string]$Out = "$env:TEMP\GMHealth\android", [string]$Config = "Default", [string]$Jdk = $env:JAVA_HOME, [string]$Sdk = $env:ANDROID_HOME, [string]$User = "", [string]$Runtime = "2024.14.4.268")
# Builds the GMHealth demo APK on this laptop, from a COPY of the project (never the repo folder).
#   powershell -ExecutionPolicy Bypass -File tools\android\build_android.ps1
# Output: <Out>\gmhealth-demo-debugkey-<yyyyMMdd-HHmm>-<commit>.apk, a release build signed with Android's
# debug key (install it with: adb install -r <apk>). -Config Autotest: the APK runs the self-test when it opens.
# Set these for your machine: -Jdk (17), -Sdk (platform 36), -User (GameMaker's user folder: licence and local_settings.json
# with the jdk / sdk / ndk paths) and -Runtime.
# Igor's release build stops at Gradle without a keystore ("path may not be null"): the script then removes the empty
# release signing from the generated Gradle project, signs with the debug key and runs assembleRelease itself.
$ErrorActionPreference = "Continue"  # PowerShell 5 turns a native tool's stderr into errors: failures are checked below
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$project = "$repo\source\GMHealth_gml"
$rt = "C:\ProgramData\GameMakerStudio2\Cache\runtimes\runtime-$Runtime"
$igor = "$rt\bin\igor\windows\x64\Igor.exe"
if (-not $User) { $User = Get-ChildItem "$env:APPDATA\GameMakerStudio2" -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'licence.plist') } | Select-Object -First 1 -ExpandProperty FullName }
$env:JAVA_HOME = $Jdk; $env:ANDROID_HOME = $Sdk; $env:ANDROID_SDK_ROOT = $Sdk
$env:GRADLE_OPTS = "-Dorg.gradle.daemon=false"   # a leftover daemon keeps Igor's log open

$stamp = Get-Date -Format "yyyyMMdd-HHmm"
$commit = (git -C $repo rev-parse --short HEAD 2>$null)
if (-not $commit) { $commit = "nocommit" } else { $commit = $commit.Trim() }
if (git -C $repo status --porcelain 2>$null) { $commit += "-dirty" }
$src = "$Out\src_$stamp"
New-Item -ItemType Directory -Force $src | Out-Null
robocopy $project $src /E /NFL /NDL /NJH /NJS /NP /XD out | Out-Null
$pkg = "com.kaguva.gmhealth"

$log = "$Out\igor_$stamp.log"
Start-Process -WindowStyle Hidden "$env:ANDROID_HOME\platform-tools\adb.exe" "start-server"; Start-Sleep 3
Push-Location $src   # Igor writes output\<Project> under the folder it starts from: keep it in the copy
& $igor -j=4 "--project=$src\GMHealth.yyp" "--user=$User" "--runtimePath=$rt" "--cache=$src\_cache" "--temp=$src\_temp" "--config=$Config" "--tf=$src\GMHealth.apk" -- Android Package *> $log
Pop-Location
$proj = "$src\_cache\android\$Config"
$gradle = "$proj\$pkg\build.gradle"
if (-not (Test-Path $gradle)) { throw "Igor made no Gradle project: see $log" }
$g = [IO.File]::ReadAllText($gradle)
$g = [regex]::Replace($g, "(?s)\tsigningConfigs \{.*?\n    \}\r?\n", "", 1)
$g = $g.Replace("signingConfig signingConfigs.release", "")
$g = $g.Replace("getIsDefault().set(true)", "getIsDefault().set(true)`n`t`t`tsigningConfig signingConfigs.debug")
[IO.File]::WriteAllText($gradle, $g)
Remove-Item "$proj\$pkg\build\outputs\apk\release\*.apk" -ErrorAction SilentlyContinue
& cmd /c "`"$proj\gradle\gradlew.bat`" -p `"$proj`" assembleRelease" *>> $log
$apk = Get-ChildItem "$proj\$pkg\build\outputs\apk\release\*.apk" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
if (-not $apk) { throw "No APK: see $log" }
$tag = if ($Config -eq "Default") { "demo" } else { $Config.ToLower() }
$final = "$Out\gmhealth-$tag-debugkey-$stamp-$commit.apk"
Copy-Item $apk $final
"APK: $final ($([math]::Round((Get-Item $final).Length/1MB, 1)) MB)"
"Log: $log"
