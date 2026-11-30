# Kujang IEC 61850 — developer entry points.
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 The Kujang IEC 61850 contributors

.PHONY: bootstrap build-lib project app test unit integration test-ieds-start test-ieds-stop dmg lint clean

TOOLS_BIN := $(wildcard .deps/tools/bin/*)
XCODEGEN := $(if $(wildcard .deps/tools/bin/xcodegen),.deps/tools/bin/xcodegen,xcodegen)

bootstrap:
	./scripts/bootstrap.sh

build-lib:
	./scripts/build-libiec61850.sh

project:
	$(XCODEGEN) generate

app: project
	xcodebuild -project KujangIEC61850.xcodeproj -scheme "Kujang IEC 61850" \
		-configuration Debug -derivedDataPath .deps/DerivedData build

unit:
	swift test --package-path Packages/IEC61850Kit

test-ieds-start:
	./scripts/run-test-ieds.sh start

test-ieds-stop:
	./scripts/run-test-ieds.sh stop

integration: test-ieds-start
	swift test --package-path Packages/IEC61850Kit
	./scripts/run-test-ieds.sh stop

test: unit integration

dmg:
	./scripts/package-dmg.sh

lint:
	swiftformat --lint App Packages/IEC61850Kit/Sources || true
	swiftlint lint App Packages/IEC61850Kit/Sources || true

clean:
	rm -rf .deps Frameworks build DerivedData dist
