#!/bin/bash
# App Store screenshots: boots the biggest iPhone or iPad simulator, signs a
# Debug build in to a real Navidrome server (Navidrome's public demo by
# default, the same one App Review uses) and shoots Home, an album, an artist
# and Now Playing at App Store sizes, under a clean 9:41 status bar.
# CI: .github/workflows/apple-screenshots.yml
#   ci-screenshots-store.sh <Drome.app> <out-dir> <iphone|ipad>
set -u
APP=$1; OUT=$2; KIND=$3
SERVER=${SHOTS_SERVER:-https://demo.navidrome.org}
USER_NAME=${SHOTS_USER:-demo}
PASSWORD=${SHOTS_PASSWORD:-demo}
mkdir -p "$OUT"
BUNDLE=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")

# A well-covered album, its artist and its first song, from the server.
read -r ALBUM ARTIST SONG < <(python3 - "$SERVER" "$USER_NAME" "$PASSWORD" <<'EOF'
import hashlib, json, secrets, sys, urllib.parse, urllib.request
server, user, password = sys.argv[1:4]
def call(endpoint, **params):
    salt = secrets.token_hex(6)
    params.update(u=user, t=hashlib.md5((password + salt).encode()).hexdigest(), s=salt,
                  v="1.16.1", c="boop-shots", f="json")
    url = f"{server}/rest/{endpoint}?{urllib.parse.urlencode(params)}"
    return json.load(urllib.request.urlopen(url, timeout=30))["subsonic-response"]
albums = []
for kind in ("frequent", "newest", "random"):
    albums = [a for a in call("getAlbumList2", type=kind, size=60).get("albumList2", {}).get("album", [])
              if a.get("coverArt") and a.get("artistId") and a.get("songCount", 0) >= 6]
    if albums:
        break
album = albums[0]
songs = call("getAlbum", id=album["id"])["album"]["song"]
print(album["id"], album["artistId"], songs[0]["id"])
print("album:", album["name"], "by", album.get("artist"), file=sys.stderr)
EOF
)
[ -n "${SONG:-}" ] || { echo "couldn't pick an album from $SERVER"; exit 1; }

# The newest runtime's biggest phone or tablet.
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
kind = sys.argv[1]
best = None
for runtime, items in json.load(sys.stdin)["devices"].items():
    if ".iOS-" not in runtime:
        continue
    version = tuple(int(x) for x in runtime.split(".iOS-")[-1].split("-"))
    for d in items:
        name = d["name"]
        if not d.get("isAvailable"):
            continue
        if kind == "ipad":
            if "iPad" not in name: continue
            score = (version, "iPad Pro" in name, "13-inch" in name)
        else:
            if "iPhone" not in name: continue
            score = (version, "Pro Max" in name, "Plus" in name or "Max" in name)
        if best is None or score > best[0]:
            best = (score, d["udid"], name, runtime)
print(best[1])
print("simulator:", best[2], best[3], file=sys.stderr)
' "$KIND")
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
xcrun simctl install "$UDID" "$APP"
xcrun simctl privacy "$UDID" grant all "$BUNDLE" 2>/dev/null || true

# shot <name> <seconds to wait first>
shot() {
    sleep "$2"
    xcrun simctl io "$UDID" screenshot "$OUT/$KIND-$1.png" > /dev/null
    echo "$KIND-$1: $(stat -f%z "$OUT/$KIND-$1.png") bytes"
}
launch() {
    xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
    xcrun simctl launch "$UDID" "$BUNDLE" \
        -ScreenshotServer "$SERVER" -ScreenshotUser "$USER_NAME" -ScreenshotPassword "$PASSWORD" "$@"
}

if [ "$KIND" = ipad ]; then
    xcrun simctl spawn "$UDID" defaults write "$BUNDLE" boop.wide.section -string home
    xcrun simctl spawn "$UDID" defaults write "$BUNDLE" boop.wide.queueShown -bool false
fi
launch
shot 1-home 40            # first launch: library index + covers over the network
xcrun simctl openurl "$UDID" "drome://album/$ALBUM"
shot 2-album 15
xcrun simctl openurl "$UDID" "drome://artist/$ARTIST"
shot 3-artist 15
xcrun simctl openurl "$UDID" "drome://track/$SONG"
shot 4-now-playing 15
if [ "$KIND" = ipad ]; then
    # The sidebar's album grid with Up Next open beside it.
    xcrun simctl spawn "$UDID" defaults write "$BUNDLE" boop.wide.section -string albums
    xcrun simctl spawn "$UDID" defaults write "$BUNDLE" boop.wide.queueShown -bool true
    launch
    shot 5-albums 25
fi
ls -la "$OUT"
