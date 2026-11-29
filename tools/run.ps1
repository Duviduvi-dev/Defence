# Kjører spillet i bakgrunnen for tester og skjermbilder, så du kan jobbe med andre ting imens:
#  - vinduet starter bitte lite i hjørnet og flyttes straks helt ut av skjermen (Session.dev_tool_setup)
#  - ingen lyd, lavere prioritet, tidsgrense
# Bruk:  powershell -File tools\run.ps1 <scene> [argumenter ...]
# Eksempel (skjermbilder):  powershell -File tools\run.ps1 battle --autotest --shot=C:\temp\bilder
# Eksempel (10 netter uten vindu):  powershell -File tools\run.ps1 battle -Headless --autotest --nights=10
param(
    [Parameter(Mandatory = $true, Position = 0)][string]$Scene,
    [switch]$Headless,
    [int]$TimeoutSec = 600,
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$GameArgs
)

$godot = "C:\Users\andre\Desktop\Godot_v4.7.2-stable_win64.exe"
$project = Split-Path -Parent $PSScriptRoot
$log = [IO.Path]::GetTempFileName()
Add-Type -AssemblyName System.Windows.Forms
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$pos = "{0},{1}" -f ($b.Right - 70), ($b.Bottom - 45)
$argsList = @("--path", "`"$project`"", "--audio-driver", "Dummy", "--log-file", "`"$log`"")
if ($Headless) { $argsList += "--headless" } else { $argsList += @("--position", $pos, "--resolution", "64x36") }
$argsList += "res://$Scene.tscn"
if ($GameArgs -and $GameArgs.Count -gt 0) {
    $argsList += "--"
    foreach ($a in $GameArgs) { $argsList += "`"$a`"" }
}
$p = Start-Process -FilePath $godot -ArgumentList $argsList -PassThru -WindowStyle Hidden
try { $p.PriorityClass = [Diagnostics.ProcessPriorityClass]::BelowNormal } catch {}
if (-not $p.WaitForExit($TimeoutSec * 1000)) {
    try { $p.Kill() } catch {}
    "TIMEOUT: $Scene ran longer than $TimeoutSec seconds and was stopped"
}
Get-Content $log | Where-Object { $_ -notmatch "^\s*$" -and $_ -notmatch "^Godot Engine" }
Remove-Item $log -ErrorAction SilentlyContinue
exit $p.ExitCode
