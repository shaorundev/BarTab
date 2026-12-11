# Command Line Tools (no Xcode) ship Swift Testing outside the default search paths.
CLT := /Library/Developer/CommandLineTools/Library/Developer
TEST_FLAGS := $(if $(findstring CommandLineTools,$(shell xcode-select -p 2>/dev/null)),\
  -Xswiftc -F -Xswiftc $(CLT)/Frameworks -Xlinker -F -Xlinker $(CLT)/Frameworks \
  -Xlinker -rpath -Xlinker $(CLT)/Frameworks -Xlinker -rpath -Xlinker $(CLT)/usr/lib,)

.PHONY: build test integration app universal run version clean

build:
	swift build

test:
	swift test $(TEST_FLAGS)

# Reads this Mac's real logs into a throwaway database and prints the totals.
integration:
	USAGEBAR_INTEGRATION=1 swift test -c release --filter Integration $(TEST_FLAGS)

app:
	scripts/build-app.sh

universal:
	scripts/build-app.sh --universal

run: app
	-pkill -x UsageBar
	open build/UsageBar.app

version:
	@scripts/version.sh

clean:
	rm -rf .build build
