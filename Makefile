SHELL := /bin/bash

.PHONY: build up down

# Build the release binary without launching the app.
build:
	swift build -c release

# Run the decoder checks, rebuild the app bundle, and launch TrackType.
up:
	./BuildAndRun.command

# Stop the running menu bar app. This is safe when TrackType is not running.
down:
	@killall TrackType 2>/dev/null || true
