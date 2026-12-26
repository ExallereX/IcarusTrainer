#!/usr/bin/env sh
# Builds IcarusTrainer-Installer.exe with the trainer from ../trainer/IcarusTrainer embedded.
set -e
cd "$(dirname "$0")"
rm -rf payload && mkdir -p payload
cp -r ../trainer/IcarusTrainer payload/
rm -f payload/IcarusTrainer/settings.txt payload/IcarusTrainer/markers.txt payload/IcarusTrainer/profile_path.txt payload/IcarusTrainer/profile_*.txt payload/IcarusTrainer/luac.out
go test ./...
GOOS=windows GOARCH=amd64 go build -ldflags "-s -w" -o IcarusTrainer-Installer.exe .
echo "built installer/IcarusTrainer-Installer.exe"
