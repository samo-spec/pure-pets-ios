#!/bin/zsh
set -euo pipefail
ROOT="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS"
DEVICE="00008110-00046D640EB8401E"
APP="/tmp/PurePetsProfileOmegaCapture2/Build/Products/Debug-iphoneos/Pure Pets.app"
OUT="$ROOT/DesignArtifacts/PetAdsPublicProfile/OMEGA-2026-12-10/captures/prototypes"
mkdir -p "$OUT"
if [[ ! -d "$APP" ]]; then echo "Missing built app: $APP" >&2; exit 2; fi
BUNDLE=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")
if [[ "${SKIP_INSTALL:-0}" != "1" ]]; then
  echo "Installing $BUNDLE from $APP"
  xcrun devicectl device install app --device "$DEVICE" "$APP"
else
  echo "Using already-installed $BUNDLE"
fi
names=(identity-first catalog-first editorial-profile chronological-stream category-sliced featured-listing)
for i in {1..6}; do
  name="${names[$i]}"
  echo "Capturing concept $i: $name"
  xcrun devicectl device process launch --device "$DEVICE" --terminate-existing "$BUNDLE" -- "-pp-public-profile-concept-$i"
  sleep 4
  xcrun devicectl device capture screenshot --device "$DEVICE" --destination "$OUT/$name.png" --quiet
done
echo "Capturing selected concept in English, dark appearance, large text"
xcrun devicectl device process launch --device "$DEVICE" --terminate-existing "$BUNDLE" -- "-pp-public-profile-concept-1" "-pp-profile-preview-ltr" "-pp-profile-preview-dark" "-pp-profile-preview-large"
sleep 4
xcrun devicectl device capture screenshot --device "$DEVICE" --destination "$OUT/identity-first-ltr-dark-large.png" --quiet
echo "Recording selected concept entrance"
xcrun devicectl device capture screen-record --device "$DEVICE" --destination "$OUT/identity-first-entrance.mp4" --duration 6 --quiet >/tmp/pp-public-profile-screen-record.log 2>&1 &
RECORD_PID=$!
sleep 0.5
xcrun devicectl device process launch --device "$DEVICE" --terminate-existing "$BUNDLE" -- "-pp-public-profile-concept-1"
wait "$RECORD_PID"
OUT_DIR="$OUT" python3 - <<'PY'
from pathlib import Path
import hashlib, json, os, re, subprocess
out=Path(os.environ["OUT_DIR"])
candidates=[("concept-01-identity-first","identity-first"),("concept-02-catalog-first","catalog-first"),("concept-03-editorial-profile","editorial-profile"),("concept-04-chronological-stream","chronological-stream"),("concept-05-category-sliced","category-sliced"),("concept-06-featured-listing","featured-listing")]
items=[]
for candidate_id,name in candidates:
    p=out/(name+".png")
    if not p.exists():
        raise SystemExit("Missing screenshot: "+str(p))
    dims=subprocess.check_output(["sips","-g","pixelWidth","-g","pixelHeight",str(p)],text=True)
    w=int(re.search(r"pixelWidth: (\d+)",dims).group(1))
    h=int(re.search(r"pixelHeight: (\d+)",dims).group(1))
    items.append({"candidateId":candidate_id,"path":"captures/prototypes/"+p.name,"sha256":hashlib.sha256(p.read_bytes()).hexdigest(),"width":w,"height":h})
if len({(x["width"],x["height"]) for x in items}) != 1:
    raise SystemExit("Prototype viewports do not match")
if len({x["sha256"] for x in items}) != 6:
    raise SystemExit("Prototype images are not distinct")
manifest={"device":"Connected iPhone","viewport":f"{items[0]['width']}x{items[0]['height']}","prototypes":items}
(out/"prototype-capture-manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
print(json.dumps({"count":len(items),"viewport":manifest["viewport"],"manifest":str(out/"prototype-capture-manifest.json")},indent=2))
PY
