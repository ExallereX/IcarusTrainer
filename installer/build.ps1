# Builds IcarusTrainer-Installer.exe with the trainer from ..\trainer\IcarusTrainer embedded.
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
if (Test-Path payload) { Remove-Item payload -Recurse -Force }
New-Item -ItemType Directory payload | Out-Null
Copy-Item ..\trainer\IcarusTrainer payload\IcarusTrainer -Recurse
Remove-Item payload\IcarusTrainer\settings.txt, payload\IcarusTrainer\markers.txt, payload\IcarusTrainer\profile_*.txt -ErrorAction SilentlyContinue
go test ./...
$env:GOOS = "windows"; $env:GOARCH = "amd64"
go build -ldflags "-s -w" -o IcarusTrainer-Installer.exe .
Write-Host "built installer\IcarusTrainer-Installer.exe"
