package main

import (
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
)

// authLimiter slows down password guessing against the companion. Every
// sign-in check that fails is counted three ways:
//
//   - per address and username: 10 failures in 10 minutes blocks that pair for
//     15 minutes. A success resets it, so a device with an old password can't
//     lock out the same listener's working devices for long.
//   - per address: 30 failures in 10 minutes (any usernames) blocks the
//     address for 30 minutes, which stops one machine trying many usernames.
//   - overall: more than 30 failures in a minute pauses new checks from
//     addresses that haven't signed in successfully in the last day, so a
//     spread-out attack can't hammer Navidrome while the household's own
//     devices keep working.
//
// Failures caused by Navidrome being down aren't counted.
type authLimiter struct {
	mu      sync.Mutex
	now     func() time.Time
	buckets map[string]*authBucket
	goodIPs map[string]time.Time

	globalStart time.Time
	globalFails int
}

type authBucket struct {
	start        time.Time
	fails        int
	blockedUntil time.Time
}

const (
	authFailWindow      = 10 * time.Minute
	authUserMaxFails    = 10
	authUserBlock       = 15 * time.Minute
	authIPMaxFails      = 30
	authIPBlock         = 30 * time.Minute
	authGlobalMaxFails  = 30 // per minute
	authGoodIPRemember  = 24 * time.Hour
	authLimiterMaxState = 20000
)

func newAuthLimiter() *authLimiter {
	return &authLimiter{now: time.Now, buckets: map[string]*authBucket{}, goodIPs: map[string]time.Time{}}
}

func userKey(ip, user string) string { return "u:" + ip + "|" + strings.ToLower(user) }
func ipKey(ip string) string         { return "i:" + ip }

// allow reports whether a new sign-in check from ip for user may go ahead,
// and if not, how long until it may.
func (l *authLimiter) allow(ip, user string) (bool, time.Duration) {
	if l == nil {
		return true, 0
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	now := l.now()
	var wait time.Duration
	for _, key := range []string{userKey(ip, user), ipKey(ip)} {
		if b := l.buckets[key]; b != nil && now.Before(b.blockedUntil) {
			if d := b.blockedUntil.Sub(now); d > wait {
				wait = d
			}
		}
	}
	if wait > 0 {
		return false, wait
	}
	if now.Sub(l.globalStart) < time.Minute && l.globalFails >= authGlobalMaxFails {
		if seen, ok := l.goodIPs[ip]; !ok || now.Sub(seen) > authGoodIPRemember {
			return false, time.Minute - now.Sub(l.globalStart)
		}
	}
	return true, 0
}

func (l *authLimiter) fail(ip, user string) {
	if l == nil {
		return
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	now := l.now()
	l.bump(userKey(ip, user), now, authUserMaxFails, authUserBlock)
	l.bump(ipKey(ip), now, authIPMaxFails, authIPBlock)
	if now.Sub(l.globalStart) >= time.Minute {
		l.globalStart, l.globalFails = now, 0
	}
	l.globalFails++
	if len(l.buckets)+len(l.goodIPs) > authLimiterMaxState {
		l.prune(now)
	}
}

func (l *authLimiter) succeed(ip, user string) {
	if l == nil {
		return
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	delete(l.buckets, userKey(ip, user))
	l.goodIPs[ip] = l.now()
}

func (l *authLimiter) bump(key string, now time.Time, max int, block time.Duration) {
	b := l.buckets[key]
	if b == nil || now.Sub(b.start) > authFailWindow {
		b = &authBucket{start: now}
		l.buckets[key] = b
	}
	b.fails++
	if b.fails >= max {
		b.blockedUntil = now.Add(block)
	}
}

func (l *authLimiter) prune(now time.Time) {
	for k, b := range l.buckets {
		if now.Sub(b.start) > authFailWindow && now.After(b.blockedUntil) {
			delete(l.buckets, k)
		}
	}
	for ip, seen := range l.goodIPs {
		if now.Sub(seen) > authGoodIPRemember {
			delete(l.goodIPs, ip)
		}
	}
}

// clientIP is the caller's address. Behind a reverse proxy on this machine or
// the local network (Tailscale Funnel, cloudflared, Caddy), the proxy's own
// address is useless, so the last X-Forwarded-For entry, the one the proxy
// appended itself, is used instead. Entries before it are whatever the client
// sent and can't be trusted.
func clientIP(r *http.Request) string {
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		host = r.RemoteAddr
	}
	remote := net.ParseIP(host)
	if remote == nil || !(remote.IsLoopback() || remote.IsPrivate()) {
		return host
	}
	if xff := r.Header.Values("X-Forwarded-For"); len(xff) > 0 {
		parts := strings.Split(xff[len(xff)-1], ",")
		if ip := net.ParseIP(strings.TrimSpace(parts[len(parts)-1])); ip != nil {
			return ip.String()
		}
	}
	return host
}
