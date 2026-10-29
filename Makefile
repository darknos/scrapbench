APP      = Scrapbench
BUILD    = build
BUNDLE   = $(BUILD)/$(APP).app
BIN      = $(shell swift build -c release --show-bin-path)
# Signing identity: "-" is ad-hoc; pass SIGN="Developer ID Application: ..." for a real one.
# A real identity gets a secure timestamp, which notarization requires; ad-hoc cannot have one.
SIGN    ?= -
TIMESTAMP = $(if $(filter -,$(SIGN)),--timestamp=none,--timestamp)
# App Store build: SIGN_APP is the "Apple Distribution" identity, SIGN_PKG the
# "3rd Party Mac Developer Installer" one, PROFILE the Mac App Store provisioning
# profile. With the defaults the app is signed ad-hoc with the sandbox entitlements
# and no .pkg is made, which is enough to test the sandbox locally.
SIGN_APP ?= -
SIGN_PKG ?= -
PROFILE  ?=
TIMESTAMP_APP = $(if $(filter -,$(SIGN_APP)),--timestamp=none,--timestamp)

VERSION = $(shell /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
DMG     = $(BUILD)/$(APP)-$(VERSION).dmg
PKG     = $(BUILD)/$(APP)-$(VERSION).pkg

ICONS    = $(BUILD)/icons/AppIcon.icns

.PHONY: build app appstore run test clean sample icons dmg

build:
	swift build -c release --product ScrapbenchApp

test:
	swift test

icons: $(ICONS)

$(ICONS): Resources/Icon/AppIcon.svg Resources/Icon/MenuIcon.svg Scripts/make-icons.sh
	mkdir -p $(BUILD)/icons
	Scripts/make-icons.sh $(BUILD)/icons

define assemble_bundle
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS $(BUNDLE)/Contents/Resources
	cp $(BIN)/ScrapbenchApp $(BUNDLE)/Contents/MacOS/$(APP)
	cp Resources/Info.plist $(BUNDLE)/Contents/Info.plist
	cp $(BUILD)/icons/AppIcon.icns $(BUILD)/icons/MenuIcon.png $(BUILD)/icons/MenuIcon@2x.png $(BUNDLE)/Contents/Resources/
	# KeyboardShortcuts ships a resource bundle for its recorder UI
	-cp -R $(BIN)/KeyboardShortcuts_KeyboardShortcuts.bundle $(BUNDLE)/Contents/Resources/ 2>/dev/null
endef

app: build $(ICONS)
	$(assemble_bundle)
	codesign --force --sign "$(SIGN)" --deep --options runtime $(TIMESTAMP) $(BUNDLE)
	@echo "built $(BUNDLE)"

# Sandboxed build for the Mac App Store. Needs `make appstore SIGN_APP=… SIGN_PKG=… PROFILE=…`
# for a real package; see docs/specs/2026-10-29-app-store-design.md.
appstore: build $(ICONS)
	$(assemble_bundle)
	cp Resources/PrivacyInfo.xcprivacy $(BUNDLE)/Contents/Resources/
	$(if $(PROFILE),cp "$(PROFILE)" $(BUNDLE)/Contents/embedded.provisionprofile,)
	# With a profile the signature also needs the application and team identifiers;
	# an ad-hoc build must not have them or it does not launch.
	$(if $(PROFILE),Scripts/appstore-entitlements.sh "$(PROFILE)" $(BUILD)/appstore.entitlements,cp Resources/Scrapbench.entitlements $(BUILD)/appstore.entitlements)
	codesign --force --sign "$(SIGN_APP)" --deep --options runtime $(TIMESTAMP_APP) \
	    --entitlements $(BUILD)/appstore.entitlements $(BUNDLE)
	$(if $(filter -,$(SIGN_PKG)),@echo "built $(BUNDLE) (ad-hoc, sandboxed, no .pkg)",\
	    productbuild --component $(BUNDLE) /Applications --sign "$(SIGN_PKG)" $(PKG) && echo "built $(PKG)")

run: app
	open $(BUNDLE)

# Plain image: the app next to an Applications symlink. Needs `make app` first.
dmg:
	Scripts/make-dmg.sh $(BUNDLE) $(DMG) "$(SIGN)"

sample:
	Scripts/make-sample.sh $(BUILD)/sample-scraps.md

clean:
	rm -rf $(BUILD) .build
