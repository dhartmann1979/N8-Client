# Einmalig unter Windows: festen Android-Signierschlüssel erzeugen und als GitHub-Secrets hinterlegen.
# Gegenstück zu tool/android-signing.sh. Braucht: keytool (Java, z. B. aus Android Studio oder Temurin) und gh (angemeldet).
#   powershell -ExecutionPolicy Bypass -File tool\android-signing.ps1
# Den erzeugten Schlüssel (n8-release.jks) und das Passwort sicher aufbewahren – ohne sie gibt es keine Android-Updates mehr.
param([string]$Out = "$HOME\n8-client-android", [string]$Repo = "dhartmann1979/N8-Client")
$ErrorActionPreference = 'Stop'
foreach ($t in 'keytool', 'gh') {
  if (-not (Get-Command $t -ErrorAction SilentlyContinue)) {
    $hint = if ($t -eq 'keytool') { 'Java installieren (z. B. winget install EclipseAdoptium.Temurin.21.JDK) oder Android Studio' } else { 'winget install GitHub.cli; danach: gh auth login' }
    throw "$t fehlt – $hint"
  }
}
gh auth status | Out-Null
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$ks = Join-Path $Out 'n8-release.jks'
if (Test-Path $ks) { throw "$ks gibt es schon – nichts überschrieben." }
$bytes = New-Object byte[] 20; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$pw = ($bytes | ForEach-Object { $_.ToString('x2') }) -join ''
keytool -genkeypair -keystore $ks -storetype PKCS12 -alias n8client -keyalg RSA -keysize 4096 -validity 36500 `
  -storepass $pw -keypass $pw -dname "CN=N8 Client, O=Die N8schicht, C=DE"
if ($LASTEXITCODE -ne 0) { throw 'keytool fehlgeschlagen' }
Set-Content -Path (Join-Path $Out 'passwort.txt') -Value $pw -NoNewline
# Rechte: nur der eigene Benutzer darf Schlüssel und Passwort lesen
icacls $Out /inheritance:r /grant:r "$($env:USERNAME):(OI)(CI)F" | Out-Null
[Convert]::ToBase64String([IO.File]::ReadAllBytes($ks)) | gh secret set ANDROID_KEYSTORE_BASE64 -R $Repo
$pw | gh secret set ANDROID_KEYSTORE_PASSWORD -R $Repo
'n8client' | gh secret set ANDROID_KEY_ALIAS -R $Repo
$pw | gh secret set ANDROID_KEY_PASSWORD -R $Repo
Write-Host "Fertig. Schlüssel und Passwort liegen in $Out – bitte sichern."
Write-Host "Ab dem nächsten Build sind alle Android-Pakete mit diesem Schlüssel signiert."
Write-Host "Neuen Build anstoßen: gh workflow run build.yml -R $Repo   (oder einen Commit pushen)"
