# CP2 physical-device evaluation over ADB (read-only on the phone except the
# reversible camera-privacy toggle and taps on Start/Stop Guidance).
# Usage (from the project root, in PowerShell):
#   powershell -ExecutionPolicy Bypass -File evaluation\device\run_device_eval.ps1 -Phase info
#   ... -Phase session -Minutes 5      (live guidance telemetry, screenshots, UI dumps)
#   ... -Phase stall                   (camera-privacy interruption test)
#   ... -Phase battery -Minutes 20     (run over Wi-Fi ADB with the USB cable unplugged)
param(
  [ValidateSet('info','session','stall','battery')] [string]$Phase = 'info',
  [int]$Minutes = 5,
  [int]$ShotEvery = 6,
  [string]$Serial = ''
)
$ErrorActionPreference = 'Continue'
$adb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
$pkg = 'com.example.listenvision'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$out = Join-Path $PSScriptRoot "runs\$stamp-$Phase"
New-Item -ItemType Directory -Force -Path $out | Out-Null
$s = @(); if ($Serial) { $s = @('-s', $Serial) }
function A { & $adb @s @args 2>&1 }
function Save($name, $text) { $text | Out-File -Encoding utf8 (Join-Path $out $name) }
function Note($t) { $line = "$(Get-Date -Format o)  $t"; Write-Host $line; Add-Content -Encoding utf8 (Join-Path $out 'run_notes.txt') $line }
function UiDump($name) {
  A shell uiautomator dump /sdcard/lv_ui.xml | Out-Null
  A pull /sdcard/lv_ui.xml (Join-Path $out "$name.xml") | Out-Null
  A shell rm /sdcard/lv_ui.xml | Out-Null
}
function Shot($name) {
  $p = Join-Path $out "$name.png"
  $psi = New-Object System.Diagnostics.ProcessStartInfo $adb
  $psi.Arguments = (($s + @('exec-out','screencap','-p')) -join ' ')
  $psi.RedirectStandardOutput = $true; $psi.UseShellExecute = $false
  $proc = [System.Diagnostics.Process]::Start($psi)
  $fs = [System.IO.File]::Create($p); $proc.StandardOutput.BaseStream.CopyTo($fs); $fs.Close(); $proc.WaitForExit()
}
function TapText($text) {
  UiDump 'tmp_tap'
  if (-not (Test-Path (Join-Path $out 'tmp_tap.xml'))) { Note "UI dump failed; could not look for '$text'"; return $false }
  [xml]$x = Get-Content (Join-Path $out 'tmp_tap.xml')
  $n = $x.SelectNodes('//node') | Where-Object { $_.text -eq $text -or $_.'content-desc' -like "*$text*" } | Select-Object -First 1
  Remove-Item (Join-Path $out 'tmp_tap.xml')
  if (-not $n) { Note "Could not find '$text' on screen"; return $false }
  $b = [regex]::Matches($n.bounds, '\d+') | ForEach-Object { [int]$_.Value }
  A shell input tap ([int](($b[0]+$b[2])/2)) ([int](($b[1]+$b[3])/2)) | Out-Null
  Note "Tapped '$text' at $($n.bounds)"; return $true
}
function Sample($i) {
  $t = Get-Date -Format o
  $bat = (A shell dumpsys battery) -join "`n"
  $cur = (A shell cat /sys/class/power_supply/battery/current_now) -join ''
  $volt = (A shell cat /sys/class/power_supply/battery/voltage_now) -join ''
  $top = (A shell top -b -n 1 -o 'PID,%CPU,RES,ARGS') | Select-String $pkg | Select-Object -First 1
  $therm = (A shell dumpsys thermalservice) | Select-String 'Thermal Status|mValue=.*mName=(AP|BAT|SKIN|CPU)' | Select-Object -First 6
  $lvl = ([regex]::Match($bat, 'level: (\d+)')).Groups[1].Value
  $tmp = ([regex]::Match($bat, 'temperature: (\d+)')).Groups[1].Value
  Add-Content -Encoding utf8 (Join-Path $out 'samples.csv') "$i,$t,$lvl,$tmp,$cur,$volt,`"$($top -replace '\s+',' ')`""
  Add-Content -Encoding utf8 (Join-Path $out 'thermal.txt') "== $t`n$($therm -join "`n")"
}

Note "Phase $Phase on $(A get-serialno)"
Save 'adb_devices.txt' (A devices -l)
$props = 'ro.product.model','ro.product.device','ro.build.version.release','ro.build.version.sdk','ro.build.fingerprint','ro.soc.model','ro.hardware'
Save 'device_props.txt' ($props | ForEach-Object { "$_=$(A shell getprop $_)" })
Save 'package.txt' ((A shell dumpsys package $pkg) | Select-String 'versionName|versionCode|lastUpdateTime|firstInstallTime|primaryCpuAbi|targetSdk')
$apk = ((A shell pm path $pkg) -join '') -replace 'package:',''
Save 'installed_apk_sha256.txt' ("$apk`n" + ((A shell sha256sum $apk) -join ''))

if ($Phase -eq 'info') {
  Save 'nnapi_features.txt' ((A shell pm list features) | Select-String 'neural|vulkan|opengles')
  Save 'neuralnetworks_services.txt' ((A shell service list) | Select-String -Pattern '\b(neural|nnapi|hexagon|eden|npu)' )
  Save 'neuralnetworks_hals.txt' ((A shell lshal) + (A shell dumpsys -l) | Select-String -Pattern 'neuralnetworks')
  Save 'dumpsys_battery.txt' (A shell dumpsys battery)
  Note 'Info phase complete'
}

if ($Phase -eq 'session' -or $Phase -eq 'battery') {
  A logcat -c | Out-Null
  $log = Start-Process -FilePath $adb -ArgumentList (($s + @('logcat','-v','threadtime')) -join ' ') -RedirectStandardOutput (Join-Path $out 'logcat_full.txt') -NoNewWindow -PassThru
  A shell dumpsys batterystats --reset | Out-Null
  if ($Phase -eq 'session') { A shell dumpsys battery unplug | Out-Null; Note 'Battery stats reset; system told the cable is unplugged (USB still charges physically)' }
  Save 'audio_before.txt' (A shell dumpsys audio)
  A shell am start -n "$pkg/.MainActivity" | Out-Null
  Start-Sleep 6
  Shot 'home'; UiDump 'ui_home'
  if (-not (TapText 'Start Guidance')) { Note 'Start Guidance not found; start it by hand within 20 s'; Start-Sleep 20 }
  Start-Sleep 5
  Set-Content -Encoding utf8 (Join-Path $out 'samples.csv') 'sample,time,battery_pct,battery_temp_decic,current_now,voltage_now,top_line'
  $end = (Get-Date).AddMinutes($Minutes); $i = 0
  while ((Get-Date) -lt $end) {
    Sample $i
    if ($i % $ShotEvery -eq 0) { Shot ("live_{0:D3}" -f $i); UiDump ("ui_live_{0:D3}" -f $i) }
    $i++; Start-Sleep 10
  }
  Save 'audio_after.txt' (A shell dumpsys audio)
  Save 'batterystats_app.txt' (A shell dumpsys batterystats --charged $pkg)
  Save 'batterystats_full.txt' (A shell dumpsys batterystats)
  Save 'gfxinfo.txt' (A shell dumpsys gfxinfo $pkg)
  Save 'meminfo.txt' (A shell dumpsys meminfo $pkg)
  TapText 'Stop Guidance' | Out-Null
  if ($Phase -eq 'session') { A shell dumpsys battery reset | Out-Null; Note 'Battery state reset to real' }
  Start-Sleep 2; Stop-Process -Id $log.Id -ErrorAction SilentlyContinue
  Select-String -Path (Join-Path $out 'logcat_full.txt') -Pattern 'tflite|TfLite|NNAPI|nnapi|delegate|XNNPACK|ListenVision|flutter|TextToSpeech|tts' |
    ForEach-Object { $_.Line } | Out-File -Encoding utf8 (Join-Path $out 'logcat_relevant.txt')
  Note "Session complete: $i samples"
}

if ($Phase -eq 'stall') {
  A logcat -c | Out-Null
  $log = Start-Process -FilePath $adb -ArgumentList (($s + @('logcat','-v','threadtime')) -join ' ') -RedirectStandardOutput (Join-Path $out 'logcat_full.txt') -NoNewWindow -PassThru
  Save 'audio_before.txt' (A shell dumpsys audio)
  A shell am start -n "$pkg/.MainActivity" | Out-Null; Start-Sleep 6
  TapText 'Start Guidance' | Out-Null; Start-Sleep 10
  Shot 'before_block'; UiDump 'ui_before_block'
  Note 'Enabling camera sensor privacy (blocks camera input)'
  Save 'privacy_enable.txt' (A shell cmd sensor_privacy enable 0 camera)
  for ($k = 1; $k -le 12; $k++) { Start-Sleep 1; if ($k % 3 -eq 0) { Shot "blocked_$k" } }
  UiDump 'ui_blocked'
  Save 'audio_during.txt' (A shell dumpsys audio)
  Note 'Disabling camera sensor privacy'
  Save 'privacy_disable.txt' (A shell cmd sensor_privacy disable 0 camera)
  Start-Sleep 10; Shot 'after_restore'; UiDump 'ui_after_restore'
  Save 'audio_after.txt' (A shell dumpsys audio)
  TapText 'Stop Guidance' | Out-Null
  Start-Sleep 2; Stop-Process -Id $log.Id -ErrorAction SilentlyContinue
  Note 'Stall phase complete'
}
Note "Output: $out"
