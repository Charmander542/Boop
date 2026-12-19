#!/usr/bin/env bash
# Every target that calls one of Apple's required-reason APIs must declare it
# in its PrivacyInfo.xcprivacy, or App Store Connect can reject the upload.
# This scans each target's source folder for those calls and checks the
# manifest that ships with it.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
exec python3 - "$ROOT/ios" <<'PY'
import pathlib, plistlib, re, sys
ios = pathlib.Path(sys.argv[1])
# target -> (folders compiled into it, folder holding its manifest)
targets = {
    "Drome (iPhone / iPad)": (["Drome"], "Drome"),
    "DromeMac": (["Drome", "DromeMac"], "Drome"),
    "DromeTV": (["Drome", "DromeTV"], "Drome"),
    "DromeMessages": (["DromeMessages"], "DromeMessages"),
    "DromeWidget": (["DromeWidget"], "DromeWidget"),
    "DromeWatch": (["DromeWatch"], "DromeWatch"),
    "DromeWatchWidget": (["DromeWatchWidget"], "DromeWatchWidget"),
}
apis = {
    "NSPrivacyAccessedAPICategoryUserDefaults": r"\bUserDefaults\b|@AppStorage|NSUserDefaults",
    "NSPrivacyAccessedAPICategoryFileTimestamp": r"creationDate|modificationDate|ModificationDate|fileModificationDate|getattrlist|\bfstat\(|\blstat\(",
    "NSPrivacyAccessedAPICategorySystemBootTime": r"systemUptime|mach_absolute_time",
    "NSPrivacyAccessedAPICategoryDiskSpace": r"volumeAvailableCapacity|systemFreeSize|systemSize|\bstatfs\(|volumeTotalCapacity",
    "NSPrivacyAccessedAPICategoryActiveKeyboards": r"activeInputModes",
}
failures = 0
for name, (folders, manifest_dir) in targets.items():
    manifest = ios / manifest_dir / "PrivacyInfo.xcprivacy"
    if not manifest.exists():
        print(f"FAIL {name}: no {manifest.relative_to(ios)}"); failures += 1; continue
    plist = plistlib.loads(manifest.read_bytes())
    declared = {e["NSPrivacyAccessedAPIType"]: e.get("NSPrivacyAccessedAPITypeReasons", [])
                for e in plist.get("NSPrivacyAccessedAPITypes", [])}
    if plist.get("NSPrivacyTracking") is not False:
        print(f"FAIL {name}: NSPrivacyTracking should be false"); failures += 1
    source = "\n".join(p.read_text(errors="ignore")
                       for folder in folders for p in (ios / folder).rglob("*")
                       if p.suffix in (".swift", ".m", ".mm", ".c"))
    for api, pattern in apis.items():
        used = re.search(pattern, source) is not None
        if used and not declared.get(api):
            print(f"FAIL {name}: uses {api} but {manifest.relative_to(ios)} doesn't declare a reason"); failures += 1
        elif used:
            print(f"ok   {name}: {api} declared ({', '.join(declared[api])})")
print("All privacy manifest checks passed" if failures == 0 else f"{failures} failure(s)")
sys.exit(1 if failures else 0)
PY
