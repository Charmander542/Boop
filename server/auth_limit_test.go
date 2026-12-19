package main

import (
	"net/http/httptest"
	"testing"
	"time"
)

func testLimiter() (*authLimiter, *time.Time) {
	l := newAuthLimiter()
	now := time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC)
	l.now = func() time.Time { return now }
	return l, &now
}

func TestAuthLimiterBlocksRepeatedFailuresForOneUser(t *testing.T) {
	l, now := testLimiter()
	for i := 0; i < authUserMaxFails; i++ {
		if ok, _ := l.allow("203.0.113.9", "alex"); !ok {
			t.Fatalf("blocked after only %d failures", i)
		}
		l.fail("203.0.113.9", "alex")
	}
	if ok, wait := l.allow("203.0.113.9", "alex"); ok || wait <= 0 {
		t.Fatalf("expected a block after %d failures", authUserMaxFails)
	}
	if ok, _ := l.allow("203.0.113.9", "sam"); !ok {
		t.Fatal("another listener at the same address shouldn't be blocked yet")
	}
	if ok, _ := l.allow("198.51.100.4", "alex"); !ok {
		t.Fatal("the same listener elsewhere shouldn't be blocked")
	}
	*now = now.Add(authUserBlock + time.Second)
	if ok, _ := l.allow("203.0.113.9", "alex"); !ok {
		t.Fatal("block should lift after it runs out")
	}
}

func TestAuthLimiterSuccessResetsTheListener(t *testing.T) {
	l, _ := testLimiter()
	for i := 0; i < authUserMaxFails-1; i++ {
		l.fail("192.0.2.1", "alex")
	}
	l.succeed("192.0.2.1", "alex")
	l.fail("192.0.2.1", "alex")
	if ok, _ := l.allow("192.0.2.1", "alex"); !ok {
		t.Fatal("a success should reset the count, so an old device can't lock out a working one")
	}
}

func TestAuthLimiterBlocksUsernameSpraying(t *testing.T) {
	l, _ := testLimiter()
	for i := 0; i < authIPMaxFails; i++ {
		l.fail("203.0.113.50", "user"+string(rune('a'+i%26))+string(rune('a'+i/26)))
	}
	if ok, _ := l.allow("203.0.113.50", "brand-new-name"); ok {
		t.Fatal("an address trying many usernames should be blocked")
	}
}

func TestAuthLimiterGlobalCapSparesKnownAddresses(t *testing.T) {
	l, _ := testLimiter()
	l.succeed("192.0.2.77", "alex") // the household signed in earlier
	for i := 0; i < authGlobalMaxFails; i++ {
		l.fail("203.0.113."+string(rune('0'+i%10))+string(rune('0'+i/10)), "x")
	}
	if ok, _ := l.allow("198.51.100.200", "someone"); ok {
		t.Fatal("new addresses should wait during a spread-out attack")
	}
	if ok, _ := l.allow("192.0.2.77", "alex"); !ok {
		t.Fatal("an address that signed in recently should keep working")
	}
}

func TestClientIPTrustsOnlyLocalProxies(t *testing.T) {
	r := httptest.NewRequest("GET", "/wishlist", nil)
	r.RemoteAddr = "127.0.0.1:51234"
	r.Header.Set("X-Forwarded-For", "6.6.6.6, 203.0.113.9")
	if got := clientIP(r); got != "203.0.113.9" {
		t.Fatalf("behind a local proxy, want the address it appended, got %s", got)
	}
	r.RemoteAddr = "198.51.100.7:4000"
	if got := clientIP(r); got != "198.51.100.7" {
		t.Fatalf("a direct internet caller can't pick its own address, got %s", got)
	}
	r = httptest.NewRequest("GET", "/wishlist", nil)
	r.RemoteAddr = "172.18.0.5:4000"
	if got := clientIP(r); got != "172.18.0.5" {
		t.Fatalf("without a forwarded header use the remote address, got %s", got)
	}
}
