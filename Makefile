.PHONY: setup icon build run app start open stop restart dump test clean

setup:
	bash Scripts/setup_python.sh

icon:
	swift Scripts/generate_icon.swift Resources/AppIcon.icns

build:
	swift build

run: build
	./.build/debug/Assistant --open

app:
	bash Scripts/build_app.sh

start: app
	open build/Assistant.app

open: app
	open build/Assistant.app --args --open

stop:
	osascript -e 'tell application "Assistant" to quit' 2>/dev/null || true
	sleep 0.4
	pkill -x Assistant 2>/dev/null || true
	pkill -x LLMTrack 2>/dev/null || true

restart: stop app
	open build/Assistant.app

dump: build
	./.build/debug/Assistant --dump

test:
	@if [ -x Modules/MacCleaner/.venv/bin/pytest ]; then \
		cd Modules/MacCleaner && .venv/bin/pytest; \
	else \
		echo "Install dev deps (`Modules/MacCleaner/.venv/bin/pip install pytest httpx`) to run backend tests."; \
	fi

clean:
	rm -rf .build build
