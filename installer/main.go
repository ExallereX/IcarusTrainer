// IcarusTrainer Installer & Launcher
// One exe that finds Icarus, installs / updates / removes the IcarusTrainer UE4SS mod,
// can install UE4SS from a zip you downloaded, and starts the game (closing a stuck
// old game process first).
package main

import (
	"archive/zip"
	"bufio"
	"embed"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"time"
)

//go:embed payload
var payload embed.FS

const (
	appID     = "1149460"
	gameExe   = "Icarus-Win64-Shipping.exe"
	win64Rel  = `steamapps\common\Icarus\Icarus\Binaries\Win64`
	modName   = "IcarusTrainer"
	cfgName   = "IcarusTrainer-Installer.cfg"
	releases  = "https://github.com/UE4SS-RE/RE-UE4SS/releases"
	keepFile  = "settings.txt" // the trainer's saved settings survive updates
)

var (
	in      = bufio.NewReader(os.Stdin)
	win64   string // ...\Icarus\Binaries\Win64
	exeDir  string
	bundled string
)

// ---------- console colours ----------
const (
	cReset = "\x1b[0m"
	cGreen = "\x1b[92m"
	cRed   = "\x1b[91m"
	cYel   = "\x1b[93m"
	cDim   = "\x1b[90m"
	cBold  = "\x1b[1m"
	cCyan  = "\x1b[96m"
)

func say(f string, a ...any)  { fmt.Printf(f+"\n", a...) }
func ok(f string, a ...any)   { say(cGreen+"  ✓ "+f+cReset, a...) }
func bad(f string, a ...any)  { say(cRed+"  ✗ "+f+cReset, a...) }
func note(f string, a ...any) { say(cYel+"  ! "+f+cReset, a...) }

func ask(prompt string) string {
	fmt.Print(cBold + prompt + cReset)
	s, _ := in.ReadString('\n')
	return strings.TrimSpace(s)
}
func yes(prompt string) bool {
	a := strings.ToLower(ask(prompt + " [y/N] "))
	return a == "y" || a == "yes"
}
func pause() { ask(cDim + "  Press Enter to continue..." + cReset) }
func cls()   { fmt.Print("\x1b[2J\x1b[H") }

// ---------- paths ----------
func exists(p string) bool { _, err := os.Stat(p); return err == nil }
func ue4ssDir() string    { return filepath.Join(win64, "ue4ss") }
func modsDir() string     { return filepath.Join(ue4ssDir(), "Mods") }
func modDir() string      { return filepath.Join(modsDir(), modName) }
func validWin64(p string) bool {
	return p != "" && exists(filepath.Join(p, gameExe))
}

func steamRoot() string {
	out, err := exec.Command("reg", "query", `HKCU\Software\Valve\Steam`, "/v", "SteamPath").Output()
	if err == nil {
		re := regexp.MustCompile(`SteamPath\s+REG_SZ\s+(.+)`)
		if m := re.FindStringSubmatch(string(out)); m != nil {
			return filepath.Clean(strings.TrimSpace(strings.ReplaceAll(m[1], "/", `\`)))
		}
	}
	return `C:\Program Files (x86)\Steam`
}

func findGame() string {
	root := steamRoot()
	libs := []string{root}
	if b, err := os.ReadFile(filepath.Join(root, "steamapps", "libraryfolders.vdf")); err == nil {
		re := regexp.MustCompile(`"path"\s+"([^"]+)"`)
		for _, m := range re.FindAllStringSubmatch(string(b), -1) {
			libs = append(libs, strings.ReplaceAll(m[1], `\\`, `\`))
		}
	}
	for _, l := range libs {
		p := filepath.Join(l, win64Rel)
		if validWin64(p) {
			return p
		}
	}
	return ""
}

func loadCfg() string {
	b, err := os.ReadFile(filepath.Join(exeDir, cfgName))
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(b))
}
func saveCfg(p string) { _ = os.WriteFile(filepath.Join(exeDir, cfgName), []byte(p), 0644) }

func pickGameFolder() {
	for {
		say("")
		say("  Paste the folder that contains " + cBold + gameExe + cReset)
		say(cDim + `  (Steam: right-click Icarus > Manage > Browse local files, then Icarus\Binaries\Win64)` + cReset)
		p := strings.Trim(ask("  Folder (empty = cancel): "), `"`)
		if p == "" {
			return
		}
		if !validWin64(p) && validWin64(filepath.Join(p, `Icarus\Binaries\Win64`)) {
			p = filepath.Join(p, `Icarus\Binaries\Win64`)
		}
		if validWin64(p) {
			win64 = p
			saveCfg(p)
			ok("Game found: %s", p)
			return
		}
		bad("%s not found there.", gameExe)
	}
}

// ---------- versions ----------
var verRe = regexp.MustCompile(`local VERSION = "([^"]+)"`)

func versionOf(b []byte) string {
	if m := verRe.FindSubmatch(b); m != nil {
		return string(m[1])
	}
	return "?"
}
func installedVersion() string {
	b, err := os.ReadFile(filepath.Join(modDir(), "Scripts", "main.lua"))
	if err != nil {
		return ""
	}
	return versionOf(b)
}
func ue4ssInstalled() bool {
	return exists(filepath.Join(win64, "dwmapi.dll")) && exists(filepath.Join(ue4ssDir(), "UE4SS.dll"))
}

// ---------- game process ----------
func gameRunning() bool {
	out, err := exec.Command("tasklist", "/FI", "IMAGENAME eq "+gameExe, "/NH", "/FO", "CSV").Output()
	return err == nil && strings.Contains(strings.ToLower(string(out)), strings.ToLower(gameExe))
}
func killGame() {
	_ = exec.Command("taskkill", "/F", "/IM", gameExe).Run()
	for i := 0; i < 20 && gameRunning(); i++ {
		time.Sleep(250 * time.Millisecond)
	}
}
func needGameClosed(action string) bool {
	if !gameRunning() {
		return true
	}
	note("Icarus is running. It has to be closed to %s.", action)
	if yes("  Close it now? (unsaved progress is lost)") {
		killGame()
		if !gameRunning() {
			ok("Game closed.")
			return true
		}
		bad("Could not close the game.")
	}
	return false
}

// ---------- actions ----------
func installTrainer() {
	if !needGameClosed("update the trainer") {
		return
	}
	if !ue4ssInstalled() {
		note("UE4SS is not installed yet - the trainer needs it to load (menu option 3).")
	}
	dst := modDir()
	saved, hadSaved := []byte(nil), false
	if b, err := os.ReadFile(filepath.Join(dst, keepFile)); err == nil {
		saved, hadSaved = b, true
	}
	n := 0
	err := fs.WalkDir(payload, "payload/"+modName, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel := strings.TrimPrefix(p, "payload/"+modName)
		target := filepath.Join(dst, filepath.FromSlash(rel))
		if d.IsDir() {
			return os.MkdirAll(target, 0755)
		}
		b, err := payload.ReadFile(p)
		if err != nil {
			return err
		}
		n++
		return os.WriteFile(target, b, 0644)
	})
	if err != nil {
		bad("Install failed: %v", err)
		return
	}
	_ = os.Remove(filepath.Join(dst, "Scripts", "luac.out"))
	if hadSaved {
		_ = os.WriteFile(filepath.Join(dst, keepFile), saved, 0644)
	}
	// older UE4SS builds load mods from mods.txt as well
	mt := filepath.Join(modsDir(), "mods.txt")
	if b, err := os.ReadFile(mt); err == nil && !strings.Contains(string(b), modName) {
		_ = os.WriteFile(mt, append([]byte(strings.TrimRight(string(b), "\r\n")+"\r\n"), []byte(modName+" : 1\r\n")...), 0644)
	}
	ok("IcarusTrainer %s installed (%d files)%s.", bundled, n, map[bool]string{true: ", your settings kept", false: ""}[hadSaved])
}

func removeTrainer() {
	if !exists(modDir()) {
		note("IcarusTrainer is not installed.")
		return
	}
	if !needGameClosed("remove the trainer") || !yes("  Remove IcarusTrainer (including its saved settings)?") {
		return
	}
	if err := os.RemoveAll(modDir()); err != nil {
		bad("Could not remove: %v", err)
		return
	}
	ok("IcarusTrainer removed. UE4SS and other mods are untouched.")
}

func findUE4SSZip() string {
	var best string
	var bestT time.Time
	for _, dir := range []string{exeDir, filepath.Join(os.Getenv("USERPROFILE"), "Downloads")} {
		matches, _ := filepath.Glob(filepath.Join(dir, "*.zip"))
		for _, m := range matches {
			name := strings.ToLower(filepath.Base(m))
			if !strings.Contains(name, "ue4ss") || strings.HasPrefix(name, "zdev") {
				continue
			}
			if st, err := os.Stat(m); err == nil && st.ModTime().After(bestT) {
				best, bestT = m, st.ModTime()
			}
		}
	}
	return best
}

func installUE4SS() {
	if ue4ssInstalled() {
		ok("UE4SS is already installed.")
		if !yes("  Reinstall it from a zip anyway?") {
			return
		}
	}
	if !needGameClosed("install UE4SS") {
		return
	}
	z := findUE4SSZip()
	if z == "" {
		say("")
		say("  1. Download the UE4SS zip (the one WITHOUT 'zDEV' in the name) from:")
		say("     " + cCyan + releases + cReset)
		say("  2. Leave it in your Downloads folder (or put it next to this installer).")
		say("  3. Choose this option again.")
		if yes("  Open the download page now?") {
			_ = exec.Command("cmd", "/c", "start", "", releases).Start()
		}
		return
	}
	say("  Using: %s", z)
	r, err := zip.OpenReader(z)
	if err != nil {
		bad("Cannot open zip: %v", err)
		return
	}
	defer r.Close()
	// the zip may wrap everything in one top folder: strip it if dwmapi.dll isn't at the root
	prefix := ""
	for _, f := range r.File {
		if strings.EqualFold(filepath.Base(f.Name), "dwmapi.dll") {
			prefix = strings.TrimSuffix(f.Name, filepath.Base(f.Name))
			break
		}
	}
	n := 0
	for _, f := range r.File {
		if !strings.HasPrefix(f.Name, prefix) {
			continue
		}
		rel := strings.TrimPrefix(f.Name, prefix)
		if rel == "" || strings.Contains(rel, "..") {
			continue
		}
		target := filepath.Join(win64, filepath.FromSlash(rel))
		if f.FileInfo().IsDir() {
			_ = os.MkdirAll(target, 0755)
			continue
		}
		// keep an existing settings ini
		if strings.EqualFold(filepath.Base(rel), "UE4SS-settings.ini") && exists(target) {
			continue
		}
		_ = os.MkdirAll(filepath.Dir(target), 0755)
		src, err := f.Open()
		if err != nil {
			bad("%s: %v", rel, err)
			continue
		}
		out, err := os.Create(target)
		if err == nil {
			_, err = io.Copy(out, src)
			out.Close()
		}
		src.Close()
		if err != nil {
			bad("%s: %v", rel, err)
			continue
		}
		n++
	}
	if ue4ssInstalled() {
		ok("UE4SS installed (%d files).", n)
	} else {
		bad("That zip did not contain dwmapi.dll + ue4ss\\UE4SS.dll - is it the right download?")
	}
}

func removeUE4SS() {
	if !ue4ssInstalled() && !exists(ue4ssDir()) {
		note("UE4SS is not installed.")
		return
	}
	note("This removes UE4SS and EVERY mod in it (IcarusTrainer included). The game itself and your saves are not touched.")
	if !needGameClosed("remove UE4SS") || !yes("  Remove UE4SS completely?") {
		return
	}
	_ = os.Remove(filepath.Join(win64, "dwmapi.dll"))
	if err := os.RemoveAll(ue4ssDir()); err != nil {
		bad("Could not remove the ue4ss folder: %v", err)
		return
	}
	ok("UE4SS removed - the game now starts without mods.")
}

func launchGame() {
	if gameRunning() {
		note("Icarus is already running.")
		say(cDim + "  If the game window never appeared, an old game process is stuck (UE4SS then hangs at" + cReset)
		say(cDim + "  'Verifying FName constructor'). Closing it fixes that." + cReset)
		if !yes("  Close the running game and start fresh?") {
			return
		}
		killGame()
	}
	if exists(modDir()) && installedVersion() != bundled {
		note("Installed trainer is %s, this installer has %s.", installedVersion(), bundled)
		if yes("  Update before starting?") {
			installTrainer()
		}
	}
	if err := exec.Command("cmd", "/c", "start", "", "steam://rungameid/"+appID).Start(); err != nil {
		bad("Could not start Steam: %v", err)
		return
	}
	ok("Starting Icarus through Steam...")
}

func openLog() {
	log := filepath.Join(ue4ssDir(), "UE4SS.log")
	if !exists(log) {
		note("No UE4SS.log yet - start the game once with UE4SS installed.")
		return
	}
	_ = exec.Command("notepad.exe", log).Start()
	ok("Opened %s", log)
}

func openFolder() { _ = exec.Command("explorer.exe", win64).Start() }

// ---------- menu ----------
func status() {
	say("")
	say(cBold+"  IcarusTrainer Installer"+cReset+cDim+"   (trainer %s inside)"+cReset, bundled)
	say(cDim + "  ─────────────────────────────────────────────" + cReset)
	if win64 == "" {
		bad("Icarus not found")
		return
	}
	say(cDim+"  Game:     "+cReset+"%s", win64)
	if ue4ssInstalled() {
		ok("UE4SS installed")
	} else {
		bad("UE4SS not installed")
	}
	switch v := installedVersion(); {
	case v == "":
		bad("IcarusTrainer not installed")
	case v == bundled:
		ok("IcarusTrainer %s (up to date)", v)
	default:
		note("IcarusTrainer %s installed - %s available", v, bundled)
	}
	if gameRunning() {
		note("Icarus is running")
	}
}

func main() {
	enableANSI()
	if p, err := os.Executable(); err == nil {
		exeDir = filepath.Dir(p)
	}
	if b, err := payload.ReadFile("payload/" + modName + "/Scripts/main.lua"); err == nil {
		bundled = versionOf(b)
	}
	win64 = loadCfg()
	if !validWin64(win64) {
		win64 = findGame()
		if win64 != "" {
			saveCfg(win64)
		}
	}
	for {
		cls()
		status()
		say("")
		if win64 == "" {
			say("  1  Choose the Icarus folder")
			say("  0  Exit")
			if ask("\n  Choice: ") == "1" {
				pickGameFolder()
				pause()
				continue
			}
			return
		}
		say("  " + cBold + "1" + cReset + "  Install / update IcarusTrainer")
		say("  " + cBold + "2" + cReset + "  Start Icarus")
		say("  " + cBold + "3" + cReset + "  Install UE4SS from a downloaded zip")
		say("  " + cBold + "4" + cReset + "  Open UE4SS.log")
		say("  " + cBold + "5" + cReset + "  Open the game folder")
		say("  " + cBold + "6" + cReset + "  Remove IcarusTrainer")
		say("  " + cBold + "7" + cReset + "  Remove UE4SS (all mods)")
		say("  " + cBold + "8" + cReset + "  Choose a different game folder")
		say("  " + cBold + "9" + cReset + "  Currencies: Ren, exotics, biomass, uranium rods")
		say("  " + cBold + "0" + cReset + "  Exit")
		c := ask("\n  Choice: ")
		say("")
		switch c {
		case "1":
			installTrainer()
		case "2":
			launchGame()
		case "3":
			installUE4SS()
		case "4":
			openLog()
		case "5":
			openFolder()
		case "6":
			removeTrainer()
		case "7":
			removeUE4SS()
		case "8":
			pickGameFolder()
		case "9":
			editCurrencies()
		case "0", "q", "":
			if c == "" {
				continue
			}
			return
		default:
			continue
		}
		pause()
	}
}
