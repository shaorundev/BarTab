# Command Line Tools (no Xcode) ship Swift Testing outside the default search paths.
CLT := /Library/Developer/CommandLineTools/Library/Developer
TEST_FLAGS := $(if $(findstring CommandLineTools,$(shell xcode-select -p 2>/dev/null)),\
  -Xswiftc -F -Xswiftc $(CLT)/Frameworks -Xlinker -F -Xlinker $(CLT)/Frameworks \
  -Xlinker -rpath -Xlinker $(CLT)/Frameworks -Xlinker -rpath -Xlinker $(CLT)/usr/lib,)

.PHONY: build test integration verify-cost app universal run version clean icon demo

build:
	swift build

test:
	swift test $(TEST_FLAGS)

# Reads this Mac's real logs into a throwaway database and prints the totals.
integration:
	BARTAB_INTEGRATION=1 swift test -c release --filter Integration $(TEST_FLAGS)

# Recomputes every stored record's cost from the raw logs and compares (needs the app's database).
verify-cost:
	@python3 -I -c 'import re; print(re.search(r"#\"\"\"\n(.*?)\n\"\"\"#", open("Sources/BarTabCore/PricingData.swift").read(), re.S).group(1))' > .build/pricing.json
	python3 -I scripts/verify-cost.py .build/pricing.json "$$HOME/Library/Application Support/BarTab/usage.sqlite"

app:
	scripts/build-app.sh

universal:
	scripts/build-app.sh --universal

run: app
	-pkill -x BarTab
	open build/BarTab.app

version:
	@scripts/version.sh

clean:
	rm -rf .build build

# Rebuild the app icon from its artwork (a full-bleed 1024x1024 PNG, generated with Codex).
icon:
	swift scripts/make-icon.swift Resources/AppIcon-artwork.png Resources/AppIcon.icns

# Re-record the README animation (docs/assets/demo.webp) with made-up data; reads nothing real.
# Needs img2webp (brew install webp).
demo: app
	build/BarTab.app/Contents/MacOS/BarTab --demo --snapshot build/reel --reel
	cd build/reel && img2webp -loop 0 -lossy -q 60 -m 6 $$(cat frames.txt) -o ../../docs/assets/demo.webp
	@ls -lh docs/assets/demo.webp
