#!/bin/zsh
set -euo pipefail
ROOT="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS"
cd "$ROOT"
plutil -lint "Pure Pets.xcodeproj/project.pbxproj"
xcodebuild -workspace "Pure Pets.xcworkspace" \
  -scheme "Pure Pets" \
  -configuration Debug \
  -destination "platform=iOS,id=00008110-00046D640EB8401E" \
  -derivedDataPath "/tmp/PurePetsProfileOmegaCapture2" \
  -clonedSourcePackagesDirPath "$HOME/Library/Developer/Xcode/DerivedData/Pure_Pets-fookfuyztpdsgrdyigbwseyhempm/SourcePackages" \
  -disableAutomaticPackageResolution \
  -skipPackageUpdates \
  -jobs 4 \
  build
