package main

import (
	"bufio"
	"bytes"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const sample = "{\r\n\t\"UserID\": \"76561190000000000\",\r\n\t\"MetaResources\": [\r\n\t\t{\r\n\t\t\t\"MetaRow\": \"Refund\",\r\n\t\t\t\"Count\": 30\r\n\t\t},\r\n\t\t{\r\n\t\t\t\"MetaRow\": \"Credits\",\r\n\t\t\t\"Count\": 1250\r\n\t\t}\r\n\t],\r\n\t\"UnlockedFlags\": [ 5, 26 ],\r\n\t\"Talents\": [ { \"RowName\": \"Workshop_X\", \"Rank\": 1, \"Big\": 12345678901234567890 } ],\r\n\t\"NextChrSlot\": 2\r\n}"

func TestWithCount(t *testing.T) {
	for _, pre := range []string{"", string(bom)} {
		b := []byte(pre + sample)
		nb, err := withCount(b, "Credits", 5000)
		if err != nil {
			t.Fatal(err)
		}
		if want := strings.Replace(string(b), "1250", "5000", 1); string(nb) != want {
			t.Fatalf("more than the number changed:\n%s", nb)
		}
		nb, err = withCount(nb, "Exotic_Uranium", 12)
		if err != nil {
			t.Fatal(err)
		}
		res, _, _, _ := metaSpan(nb)
		if n, has := countOf(res, "Exotic_Uranium"); !has || n != 12 || len(res) != 3 || res[0] != (metaRes{"Refund", 30}) {
			t.Fatalf("added wrong: %v", res)
		}
		if !strings.HasSuffix(string(nb), sample[strings.Index(sample, ",\r\n\t\"UnlockedFlags\""):]) {
			t.Fatal("rest of the file changed")
		}
	}
	if nb, err := withCount([]byte(`{"MetaResources":[],"A":1}`), "Biomass", 3); err != nil || !bytes.Contains(nb, []byte(`"Biomass"`)) {
		t.Fatalf("empty list: %v", err)
	}
}

func TestRefusesUnknownFiles(t *testing.T) {
	for _, s := range []string{"", "{", "[]", `{"A":1}`, `{"MetaResources":null}`, `{"MetaResources":{}}`, `{"MetaResources":[{"MetaRow":"Credits","Count":1,"X":2}]}`,
		`{"MetaResources":[{"MetaRow":"Credits","Count":"1"}]}`, `{"MetaResources":[],"MetaResources":[]}`, "\xff\xfe{\x00}\x00"} {
		if _, err := withCount([]byte(s), "Credits", 1); err == nil {
			t.Fatalf("accepted %q", s)
		}
	}
}

func TestEditAndRestore(t *testing.T) {
	t.Setenv("LOCALAPPDATA", t.TempDir())
	p := filepath.Join(savedDir(), "PlayerData", "7656", "Profile.json")
	os.MkdirAll(filepath.Dir(p), 0755)
	os.WriteFile(p, []byte(sample), 0644)
	read := func() string { b, _ := os.ReadFile(p); return string(b) }
	run := func(s string) { in = bufio.NewReader(strings.NewReader(s)); editCurrencies() }

	run("1\n9999\nn\n1\n-5\n1\n1000001\n1\nabc\n\n") // refused, negative, too much, no number
	if read() != sample {
		t.Fatal("changed without a yes or with a bad number")
	}
	run("1\n9999\ny\n3\n50\ny\n\n")
	res, _, _, _ := metaSpan([]byte(read()))
	if a, _ := countOf(res, "Credits"); a != 9999 {
		t.Fatalf("ren: %v", res)
	}
	if a, _ := countOf(res, "Exotic_Red"); a != 50 {
		t.Fatalf("stabilized: %v", res)
	}
	bks, _ := filepath.Glob(filepath.Join(backupDir(p), "*.json"))
	if len(bks) != 2 {
		t.Fatalf("%d backups", len(bks))
	}
	if fs, _ := filepath.Glob(filepath.Join(filepath.Dir(p), "*")); len(fs) != 1 {
		t.Fatalf("files left next to the profile: %v", fs)
	}
	// oldest backup = the file from before the first change
	run("r\n2\ny\n\n")
	if read() != sample {
		t.Fatal("restore")
	}
}
