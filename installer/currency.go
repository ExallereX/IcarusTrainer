package main

// Currency editor. Ren, exotics and the other currencies of the workshop / orbital exchange are kept
// in the player's own save: %LocalAppData%\Icarus\Saved\PlayerData\<SteamID>\Profile.json, list "MetaResources".
// Only that list is rewritten, every other byte of the file stays. A copy is made before every change.

import (
	"bytes"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"sort"
	"strconv"
	"strings"
	"time"
)

type metaRes struct {
	Row   string
	Count int64
}

const maxCount = 1000000

var currencies = []struct{ row, name string }{
	{"Credits", "Ren"},
	{"Exotic1", "Exotics"},
	{"Exotic_Red", "Stabilized Exotics"},
	{"Biomass", "Legendary Biomass"},
	{"Exotic_Uranium", "Uranium Rods"},
}

func savedDir() string { return filepath.Join(os.Getenv("LOCALAPPDATA"), "Icarus", "Saved") }

// findProfiles lists all Profile.json files, last used first.
func findProfiles() []string {
	list, _ := filepath.Glob(filepath.Join(savedDir(), "PlayerData", "*", "Profile.json"))
	at := func(p string) time.Time {
		if st, err := os.Stat(p); err == nil {
			return st.ModTime()
		}
		return time.Time{}
	}
	sort.SliceStable(list, func(i, j int) bool { return at(list[i]).After(at(list[j])) })
	return list
}

var bom = []byte{0xEF, 0xBB, 0xBF}

// metaSpan returns the list and its byte range in the file.
func metaSpan(b []byte) (res []metaRes, from, to int, err error) {
	off := 0
	if bytes.HasPrefix(b, bom) {
		off = len(bom)
	}
	body := b[off:]
	if !json.Valid(body) {
		return nil, 0, 0, fmt.Errorf("the file is not valid JSON (or not UTF-8)")
	}
	d := json.NewDecoder(bytes.NewReader(body))
	if t, e := d.Token(); e != nil || t != json.Delim('{') {
		return nil, 0, 0, fmt.Errorf("unexpected start of the file")
	}
	found := false
	for d.More() {
		k, e := d.Token()
		if e != nil {
			return nil, 0, 0, e
		}
		var raw json.RawMessage
		if e := d.Decode(&raw); e != nil {
			return nil, 0, 0, e
		}
		if k != "MetaResources" {
			continue
		}
		if found {
			return nil, 0, 0, fmt.Errorf("MetaResources is in the file twice")
		}
		found = true
		to = off + int(d.InputOffset())
		from = to - len(raw)
		var items []map[string]json.RawMessage
		if e := json.Unmarshal(raw, &items); e != nil || items == nil {
			return nil, 0, 0, fmt.Errorf("MetaResources is not a list")
		}
		for _, it := range items {
			var m metaRes
			if len(it) != 2 || json.Unmarshal(it["MetaRow"], &m.Row) != nil || json.Unmarshal(it["Count"], &m.Count) != nil {
				return nil, 0, 0, fmt.Errorf("MetaResources has a form this tool does not know")
			}
			res = append(res, m)
		}
	}
	if !found {
		return nil, 0, 0, fmt.Errorf("MetaResources not found")
	}
	return res, from, to, nil
}

func countOf(res []metaRes, row string) (int64, bool) {
	for _, m := range res {
		if m.Row == row {
			return m.Count, true
		}
	}
	return 0, false
}

// withCount returns the file with one currency changed or added.
func withCount(b []byte, row string, n int64) ([]byte, error) {
	res, from, to, err := metaSpan(b)
	if err != nil {
		return nil, err
	}
	out := append([]metaRes(nil), res...)
	hit := false
	for i := range out {
		if out[i].Row == row {
			out[i].Count, hit = n, true
		}
	}
	if !hit {
		out = append(out, metaRes{row, n})
	}
	nl := "\n"
	if bytes.Contains(b, []byte("\r\n")) {
		nl = "\r\n"
	}
	var s strings.Builder
	s.WriteString("[")
	for i, m := range out {
		name, _ := json.Marshal(m.Row)
		if i > 0 {
			s.WriteString(",")
		}
		s.WriteString(nl + "\t\t{" + nl + "\t\t\t\"MetaRow\": " + string(name) + "," + nl + "\t\t\t\"Count\": " + strconv.FormatInt(m.Count, 10) + nl + "\t\t}")
	}
	s.WriteString(nl + "\t]")
	nb := append(append(append([]byte(nil), b[:from]...), s.String()...), b[to:]...)

	// proof: readable, the list is what we wanted, everything else is the same
	got, _, _, err := metaSpan(nb)
	if err != nil || !reflect.DeepEqual(got, out) {
		return nil, fmt.Errorf("check after the change failed (%v)", err)
	}
	rest := func(x []byte) (m map[string]json.RawMessage) {
		_ = json.Unmarshal(bytes.TrimPrefix(x, bom), &m)
		delete(m, "MetaResources")
		return
	}
	if !reflect.DeepEqual(rest(b), rest(nb)) {
		return nil, fmt.Errorf("check after the change failed (other data differs)")
	}
	return nb, nil
}

func backupDir(profile string) string {
	return filepath.Join(savedDir(), "IcarusTrainer_Backups", filepath.Base(filepath.Dir(profile)))
}

// backup copies the file; outside PlayerData, so neither the game nor the Steam cloud picks it up.
func backup(profile string, b []byte) (string, error) {
	dir := backupDir(profile)
	if err := os.MkdirAll(dir, 0755); err != nil {
		return "", err
	}
	base := filepath.Join(dir, "Profile_"+time.Now().Format("2006-01-02_15-04-05"))
	p := base + ".json"
	for i := 2; exists(p); i++ {
		p = fmt.Sprintf("%s_%d.json", base, i)
	}
	if err := os.WriteFile(p, b, 0644); err != nil {
		return "", err
	}
	if c, err := os.ReadFile(p); err != nil || !bytes.Equal(c, b) {
		return "", fmt.Errorf("the backup could not be read back")
	}
	return p, nil
}

// replaceFile writes next to the file first, so a crash never leaves half a profile.
func replaceFile(p string, b []byte) error {
	tmp := p + ".ictmp"
	if err := os.WriteFile(tmp, b, 0644); err != nil {
		return err
	}
	if err := os.Rename(tmp, p); err != nil {
		_ = os.Remove(tmp)
		return err
	}
	return nil
}

func setCurrency(profile, row string, n int64) (string, error) {
	b, err := os.ReadFile(profile)
	if err != nil {
		return "", err
	}
	nb, err := withCount(b, row, n)
	if err != nil {
		return "", err
	}
	bk, err := backup(profile, b)
	if err != nil {
		return "", fmt.Errorf("no backup, nothing changed: %v", err)
	}
	return bk, replaceFile(profile, nb)
}

func restoreProfile(profile string) {
	list, _ := filepath.Glob(filepath.Join(backupDir(profile), "Profile_*.json"))
	if len(list) == 0 {
		note("No backups yet.")
		return
	}
	sort.Sort(sort.Reverse(sort.StringSlice(list)))
	if len(list) > 9 {
		list = list[:9]
	}
	for i, p := range list {
		say("  %d  %s", i+1, filepath.Base(p))
	}
	i, err := strconv.Atoi(ask("\n  Which backup (empty = cancel): "))
	if err != nil || i < 1 || i > len(list) {
		return
	}
	note("The whole profile goes back to that moment, talents and workshop unlocks included.")
	if !yes("  Restore it?") || !needGameClosed("restore a backup") {
		return
	}
	old, err := os.ReadFile(list[i-1])
	if err != nil {
		bad("%v", err)
		return
	}
	if _, _, _, err := metaSpan(old); err != nil {
		bad("This backup is damaged: %v", err)
		return
	}
	cur, err := os.ReadFile(profile)
	if err == nil {
		_, err = backup(profile, cur)
	}
	if err == nil {
		err = replaceFile(profile, old)
	}
	if err != nil {
		bad("Not restored: %v", err)
		return
	}
	ok("Restored.")
}

func editCurrencies() {
	profs := findProfiles()
	if len(profs) == 0 {
		bad("No Profile.json found in %s", filepath.Join(savedDir(), "PlayerData"))
		return
	}
	prof := profs[0]
	if len(profs) > 1 {
		say("  More than one Steam account has a profile (last used first):")
		for i, p := range profs {
			say("  %d  %s", i+1, filepath.Base(filepath.Dir(p)))
		}
		i, err := strconv.Atoi(ask("\n  Which one: "))
		if err != nil || i < 1 || i > len(profs) {
			return
		}
		prof = profs[i-1]
	}
	// the trainer's own menu (Bonuses) uses the same file
	if exists(modDir()) {
		_ = os.WriteFile(filepath.Join(modDir(), "profile_path.txt"), []byte(prof), 0644)
	}
	for {
		b, err := os.ReadFile(prof)
		var res []metaRes
		if err == nil {
			res, _, _, err = metaSpan(b)
		}
		if err != nil {
			bad("Cannot use %s: %v", prof, err)
			return
		}
		say("")
		say(cBold + "  Currencies" + cReset + cDim + "   (account " + filepath.Base(filepath.Dir(prof)) + ")" + cReset)
		for i, c := range currencies {
			n, has := countOf(res, c.row)
			v := strconv.FormatInt(n, 10)
			if !has {
				v = "0 (not in the profile yet)"
			}
			say("  %d  %-20s %s", i+1, c.name, v)
		}
		say("  r  Restore a backup")
		c := strings.ToLower(ask("\n  Which one (empty = back): "))
		if c == "" {
			return
		}
		if c == "r" {
			restoreProfile(prof)
			continue
		}
		i, err := strconv.Atoi(c)
		if err != nil || i < 1 || i > len(currencies) {
			continue
		}
		cur := currencies[i-1]
		n, err := strconv.ParseInt(ask(fmt.Sprintf("  New amount of %s (0 - %d): ", cur.name, maxCount)), 10, 64)
		if err != nil || n < 0 || n > maxCount {
			bad("Not a number from 0 to %d, nothing changed.", maxCount)
			continue
		}
		was, _ := countOf(res, cur.row)
		if !yes(fmt.Sprintf("  %s: %d -> %d. Save?", cur.name, was, n)) {
			continue
		}
		bk, err := setCurrency(prof, cur.row, n)
		if err != nil {
			bad("Not changed: %v", err)
			continue
		}
		ok("%s is now %d. Backup: %s", cur.name, n, bk)
		if gameRunning() {
			note("Icarus is running: open the exchange again to see it.")
		}
	}
}
