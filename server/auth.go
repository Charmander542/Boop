package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"strconv"
	"sync"
	"time"
)

// navidromeVerifier authenticates requests by replaying the caller's Subsonic
// token credentials (u, t, s) against the Navidrome `ping` endpoint. No
// passwords are ever stored here; Navidrome remains the single source of
// truth for identity. Successful verifications are cached briefly so bursts
// of app traffic do not hammer Navidrome.
type navidromeVerifier struct {
	baseURL string
	ttl     time.Duration
	client  *http.Client

	mu    sync.Mutex
	cache map[string]time.Time // sha256(u|t|s) -> expiry

	// limiter throttles failed sign-in checks (auth_limit.go).
	limiter *authLimiter
}

// errNavidromeUnreachable marks failures that say nothing about the caller's
// password, so they don't count against them.
var errNavidromeUnreachable = errors.New("navidrome unreachable")

func newNavidromeVerifier(baseURL string, ttl time.Duration) *navidromeVerifier {
	return &navidromeVerifier{
		baseURL: baseURL,
		ttl:     ttl,
		client:  &http.Client{Timeout: 25 * time.Second},
		cache:   map[string]time.Time{},
		limiter: newAuthLimiter(),
	}
}

func credentialKey(user, token, salt string) string {
	sum := sha256.Sum256([]byte(user + "|" + token + "|" + salt))
	return hex.EncodeToString(sum[:])
}

// isCached reports whether these exact credentials passed recently.
func (v *navidromeVerifier) isCached(user, token, salt string) bool {
	if v == nil || user == "" || token == "" || salt == "" {
		return false
	}
	key := credentialKey(user, token, salt)
	v.mu.Lock()
	defer v.mu.Unlock()
	exp, ok := v.cache[key]
	return ok && time.Now().Before(exp)
}

type subsonicPingResponse struct {
	SubsonicResponse struct {
		Status string `json:"status"`
		Error  struct {
			Code    int    `json:"code"`
			Message string `json:"message"`
		} `json:"error"`
	} `json:"subsonic-response"`
}

func (v *navidromeVerifier) verify(ctx context.Context, user, token, salt string) error {
	if user == "" || token == "" || salt == "" {
		return fmt.Errorf("missing credentials")
	}

	key := credentialKey(user, token, salt)

	v.mu.Lock()
	if exp, ok := v.cache[key]; ok && time.Now().Before(exp) {
		v.mu.Unlock()
		return nil
	}
	v.mu.Unlock()

	q := url.Values{}
	q.Set("u", user)
	q.Set("t", token)
	q.Set("s", salt)
	q.Set("v", "1.16.1")
	q.Set("c", "drome-server")
	q.Set("f", "json")

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, v.baseURL+"/rest/ping.view?"+q.Encode(), nil)
	if err != nil {
		return err
	}
	resp, err := v.client.Do(req)
	if err != nil {
		return fmt.Errorf("%w: %v", errNavidromeUnreachable, err)
	}
	defer resp.Body.Close()

	var ping subsonicPingResponse
	if err := json.NewDecoder(resp.Body).Decode(&ping); err != nil {
		return fmt.Errorf("%w: bad response: %v", errNavidromeUnreachable, err)
	}
	if ping.SubsonicResponse.Status != "ok" {
		return fmt.Errorf("navidrome rejected credentials: %s", ping.SubsonicResponse.Error.Message)
	}

	v.mu.Lock()
	v.cache[key] = time.Now().Add(v.ttl)
	v.mu.Unlock()
	return nil
}

type contextKey string

const userContextKey contextKey = "drome.user"

// requireAuth wraps a handler, verifying Subsonic credentials passed either
// as query parameters (u, t, s — same convention as the Subsonic API) or as
// X-Drome-User / X-Drome-Token / X-Drome-Salt headers.
func (s *server) requireAuth(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		user := r.URL.Query().Get("u")
		token := r.URL.Query().Get("t")
		salt := r.URL.Query().Get("s")
		if user == "" {
			user = r.Header.Get("X-Drome-User")
			token = r.Header.Get("X-Drome-Token")
			salt = r.Header.Get("X-Drome-Salt")
		}

		ip := clientIP(r)
		var limiter *authLimiter
		if s.navidrome != nil {
			limiter = s.navidrome.limiter
		}
		if !s.navidrome.isCached(user, token, salt) {
			if ok, wait := limiter.allow(ip, user); !ok {
				w.Header().Set("Retry-After", strconv.Itoa(int(wait.Seconds())+1))
				writeError(w, http.StatusTooManyRequests, "too many failed sign-ins; try again later")
				return
			}
		}
		if err := s.navidrome.verify(r.Context(), user, token, salt); err != nil {
			if errors.Is(err, errNavidromeUnreachable) {
				logf("auth: %v", err)
				writeError(w, http.StatusUnauthorized, "authentication failed: the music server didn't answer")
				return
			}
			limiter.fail(ip, user)
			logf("auth: failed sign-in for %q from %s", user, ip)
			writeError(w, http.StatusUnauthorized, "authentication failed")
			return
		}
		limiter.succeed(ip, user)
		// Cache verified Subsonic creds so background downloads can update
		// Navidrome playlists even when DROME_NAVIDROME_SCAN_* is unset.
		if s.library != nil && user != "" && token != "" && salt != "" {
			s.library.rememberOperatorCreds(subsonicCreds{user: user, token: token, salt: salt})
		}

		s.noteProfile(user)

		next(w, r.WithContext(context.WithValue(r.Context(), userContextKey, user)))
	}
}

func requestUser(r *http.Request) string {
	u, _ := r.Context().Value(userContextKey).(string)
	return u
}
