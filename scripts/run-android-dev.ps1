# run-android-dev.ps1 - Lanza la app en un Android por USB contra el Chorus local.
#
# El movil no resuelve "chorus-app" ni llega a 127.0.0.1 del PC, asi que se
# redirige su puerto 9600 al servicio Chorus de dev (127.0.0.1:9600) con
# `adb reverse`. Chorus delega el login en osap-auth, como en la web.
param(
    [string]$Device = "",
    [int]$Port = 9600
)
$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent $PSScriptRoot)

$serial = $Device
if (-not $serial) {
    $lines = adb devices | Select-Object -Skip 1 | Where-Object { $_.Trim() }
    $ready = $lines | Where-Object { $_ -match "\tdevice$" } | Select-Object -First 1
    if ($ready) {
        $serial = ($ready -split "\t")[0]
    } elseif ($lines | Where-Object { $_ -match "\tunauthorized$" }) {
        throw "Movil conectado pero sin autorizar: desbloquealo y acepta 'Permitir depuracion USB'."
    } else {
        throw "No hay ningun Android conectado (revisa cable USB y 'Depuracion USB')."
    }
}

adb -s $serial reverse "tcp:$Port" "tcp:$Port" | Out-Null
adb -s $serial reverse "tcp:8200" "tcp:8200" | Out-Null
Write-Host "adb reverse tcp:$Port -> PC 127.0.0.1:$Port ($serial)" -ForegroundColor Green
Write-Host "adb reverse tcp:8200 -> PC 127.0.0.1:8200 (osap-auth alta)" -ForegroundColor Green

if ($Port -eq 9600) {
    flutter run -d $serial --dart-define=APP_ENV=dev
} else {
    flutter run -d $serial --dart-define=APP_ENV=dev --dart-define=CHORUS_API_BASE_URL=http://127.0.0.1:$Port
}

