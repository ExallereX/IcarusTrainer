package main

import (
	"archive/zip"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestInstallKeepsSettings(t *testing.T) {
	win64 = t.TempDir()
	exeDir = t.TempDir()
	os.WriteFile(filepath.Join(win64, gameExe), []byte("x"), 0644)
	b, _ := payload.ReadFile("payload/IcarusTrainer/Scripts/main.lua")
	bundled = versionOf(b)
	os.MkdirAll(modDir(), 0755)
	os.WriteFile(filepath.Join(modDir(), "settings.txt"), []byte("fov=150"), 0644)
	os.MkdirAll(modsDir(), 0755)
	os.WriteFile(filepath.Join(modsDir(), "mods.txt"), []byte("Keybinds : 1\r\n"), 0644)
	installTrainer()
	if installedVersion() != bundled {
		t.Fatalf("version %q vs %q", installedVersion(), bundled)
	}
	s, _ := os.ReadFile(filepath.Join(modDir(), "settings.txt"))
	if string(s) != "fov=150" {
		t.Fatalf("settings lost: %q", s)
	}
	m, _ := os.ReadFile(filepath.Join(modsDir(), "mods.txt"))
	if !strings.Contains(string(m), "IcarusTrainer : 1") {
		t.Fatalf("mods.txt not updated: %q", m)
	}
}

func TestUE4SSZipWithTopFolder(t *testing.T) {
	win64 = t.TempDir()
	exeDir = t.TempDir()
	zp := filepath.Join(exeDir, "UE4SS_v4.0.0.zip")
	f, _ := os.Create(zp)
	w := zip.NewWriter(f)
	for _, n := range []string{"UE4SS_v4/dwmapi.dll", "UE4SS_v4/ue4ss/UE4SS.dll", "UE4SS_v4/ue4ss/Mods/mods.txt"} {
		x, _ := w.Create(n)
		x.Write([]byte("data"))
	}
	w.Close()
	f.Close()
	installUE4SS()
	if !ue4ssInstalled() {
		t.Fatal("ue4ss not installed from zip")
	}
}
