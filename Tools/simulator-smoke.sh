#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys;print(next(d["udid"] for key,ls in reversed(list(json.load(sys.stdin)["devices"].items())) if "iOS" in key for d in ls if d["name"].startswith("iPhone")))')
xcrun simctl boot "$device" || true
xcrun simctl bootstatus "$device" -b
# Generate a temporary test target on the CI runner.
ruby -rxcodeproj <<'RUBY'
p = Xcodeproj::Project.open('AnPi.xcodeproj')
app = p.targets.first
t = p.new_target(:ui_test_bundle, 'SmokeUI', :ios, '16.0')
t.add_dependency(app)
t.add_file_references([p.main_group.new_file('Checks/SmokeUI.swift')])
t.build_configurations.each do |c|
  c.build_settings.merge!({'PRODUCT_NAME'=>'SmokeUI','PRODUCT_BUNDLE_IDENTIFIER'=>'com.anpi.smoketests','GENERATE_INFOPLIST_FILE'=>'YES','TEST_TARGET_NAME'=>'AnPi','SWIFT_VERSION'=>'5.0'})
end
p.save
s = Xcodeproj::XCScheme.new
s.configure_with_targets(app,t)
s.save_as(p.path,'SmokeUI',true)
RUBY
args=(ARCHS=arm64 ONLY_ACTIVE_ARCH=YES -project AnPi.xcodeproj -scheme SmokeUI -destination "id=$device" -derivedDataPath build/sim -configuration Debug)
xcodebuild "${args[@]}" build-for-testing
xcrun simctl install "$device" build/sim/Build/Products/Debug-iphonesimulator/AnPi.app
docs="$(xcrun simctl get_app_container "$device" com.anpi.j2me.dev data)/Documents"
mkdir -p "$docs"
cp Diagnostic/KeyProbe.jar "$docs/AnPiProbe.jar"
python3 - "$docs/AnPiArchive.zip" <<'PY'
import io,sys,zipfile
with zipfile.ZipFile('Diagnostic/KeyProbe.jar') as z: entries={n:z.read(n) for n in z.namelist()}
entries['META-INF/MANIFEST.MF']=entries['META-INF/MANIFEST.MF'].replace(b'AnPi Key Probe',b'AnPi ZIP Probe')
buf=io.BytesIO()
with zipfile.ZipFile(buf,'w') as z:
    for k,v in entries.items(): z.writestr(k,v)
with zipfile.ZipFile(sys.argv[1],'w') as z:
    z.write('Diagnostic/KeyProbe.jar','first.jar')
    z.writestr('second.jar',buf.getvalue())
PY
xcodebuild "${args[@]}" -parallel-testing-enabled NO -resultBundlePath build/Smoke.xcresult test-without-building
