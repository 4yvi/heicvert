.PHONY: build test app run clean
build:
	swift build -c release
test:
	swift test
app:
	scripts/package.sh
run: app
	open dist/Heicvert.app
clean:
	rm -rf .build dist
