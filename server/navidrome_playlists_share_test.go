package main

import (
	"testing"
)

func TestShareImportedPlaylist(t *testing.T) {
	saved := privatePlaylistOwners
	defer func() { privatePlaylistOwners = saved }()
	privatePlaylistOwners = parseOwnerList(" Alex , sam ")
	cases := []struct {
		owner string
		want  bool
	}{
		{"alex", false},
		{"ALEX", false},
		{" Sam ", false},
		{"alice", true},
		{"bubba", true},
		{"", true},
	}
	for _, tc := range cases {
		if got := shareImportedPlaylist(tc.owner); got != tc.want {
			t.Fatalf("shareImportedPlaylist(%q)=%v want %v", tc.owner, got, tc.want)
		}
	}
	privatePlaylistOwners = parseOwnerList("")
	if !shareImportedPlaylist("alex") {
		t.Fatal("with no private owners every import is shared")
	}
}
