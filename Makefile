PROJECT := BriffJason.xcodeproj
SCHEME := BriffJason
DERIVED := .build/DerivedData
DESTINATION := platform=macOS
XCODE_TEST = xcodebuild -project $(PROJECT) -scheme $(SCHEME) \
	-configuration Debug -derivedDataPath $(DERIVED) -destination '$(DESTINATION)' \
	CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual

.PHONY: app build project unit-test ui-test test icon archive notarize run clean

app build:
	./scripts/build-app.sh Release

project:
	python3 scripts/generate_project.py

unit-test: project
	$(XCODE_TEST) test -only-testing:BriffJasonTests

ui-test: project
	$(XCODE_TEST) test -only-testing:BriffJasonUITests

test: project
	$(XCODE_TEST) test

icon:
	swift scripts/make_icon.swift

archive:
	./scripts/archive-appstore.sh

notarize:
	./scripts/notarize-developer-id.sh

run: app
	open "build/Briff Jason.app"

clean:
	rm -rf .build build
