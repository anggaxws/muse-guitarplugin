.DEFAULT_GOAL := all
CXXFLAGS = -std=c++17 -O2 -Wall -ISources
.PHONY: all test audio
audio:
	mkdir -p build
	clang++ $(CXXFLAGS) Tests/audio.cpp -o build/audio
	build/audio
test: audio
	clang++ $(CXXFLAGS) Tests/buzz.cpp -o build/buzz
	build/buzz
	clang++ $(CXXFLAGS) Tests/pitch.cpp -o build/pitch
	build/pitch
	clang++ $(CXXFLAGS) Tests/bench.cpp -o build/bench
	build/bench
	clang++ $(CXXFLAGS) Tests/parts.cpp -o build/parts
	build/parts
	swiftc -module-cache-path build/cache Sources/Model.swift Tests/main.swift -o build/model
	build/model
	$(MAKE) host
SWIFT = swiftc -module-cache-path build/cache -swift-version 5
UNIT = Sources/Model.swift Sources/Unit.swift -import-objc-header Sources/Bridge.h build/Bridge.o -lc++
host:
	clang++ $(CXXFLAGS) -fblocks -fobjc-arc -c Sources/Bridge.mm -o build/Bridge.o
	$(SWIFT) $(UNIT) Tests/Harmonics.swift Tests/Host/main.swift -o build/host
	build/host

APP = build/Muse.app/Contents
EXT = $(APP)/PlugIns/MuseEffect.appex/Contents
SIGN ?= -
export MACOSX_DEPLOYMENT_TARGET = 13.0
all: test
	mkdir -p $(APP)/MacOS $(EXT)/MacOS
	python3 Sources/Info.py $(APP)
	$(SWIFT) -O -parse-as-library Sources/App.swift -o $(APP)/MacOS/Muse
	$(SWIFT) -O -application-extension -parse-as-library $(UNIT) Sources/Factory.swift Sources/Editor.swift -Xlinker -e -Xlinker _NSExtensionMain -o $(EXT)/MacOS/MuseEffect
	codesign --force --sign "$(SIGN)" --entitlements build/sandbox.plist $(APP)/PlugIns/MuseEffect.appex
	codesign --force --sign "$(SIGN)" --entitlements build/sandbox.plist build/Muse.app
	sh Tests/package.sh

.PHONY: validate
validate:
	$(SWIFT) Tests/Harmonics.swift Tests/Registered/main.swift -o build/registered
	open build/Muse.app
	sleep 3
	auval -v aufx MsDs Angw
	build/registered

.PHONY: stress
stress:
	mkdir -p build
	clang++ $(CXXFLAGS) Tests/stress.cpp -o build/stress
	build/stress
