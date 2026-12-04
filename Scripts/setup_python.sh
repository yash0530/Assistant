#!/bin/bash
set -euo pipefail

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )/.." && pwd )"
MAC_CLEANER_SRC="$DIR/Modules/MacCleaner/backend"
APP_SUPPORT_DIR="$HOME/Library/Application Support/Assistant"
VENV_DIR="$APP_SUPPORT_DIR/venv"
RUNTIME_BACKEND_DIR="$APP_SUPPORT_DIR/MacCleaner"

PYTHON_BIN=""
for candidate in \
    /opt/homebrew/bin/python3.13 \
    /opt/homebrew/bin/python3.12 \
    /opt/homebrew/bin/python3.11 \
    /opt/homebrew/bin/python3.10 \
    /opt/homebrew/bin/python3 \
    /usr/local/bin/python3 \
    "$(command -v python3 || true)"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then
        if "$candidate" -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)" 2>/dev/null; then
            PYTHON_BIN="$candidate"
            break
        fi
    fi
done

if [ -z "$PYTHON_BIN" ]; then
    echo "❌ Python 3.9+ is required for the Mac Cleaner module."
    exit 1
fi

mkdir -p "$APP_SUPPORT_DIR" "$RUNTIME_BACKEND_DIR"

if [ ! -x "$VENV_DIR/bin/python" ]; then
    echo "🐍 Creating Python venv at $VENV_DIR using $PYTHON_BIN..."
    "$PYTHON_BIN" -m venv "$VENV_DIR"
fi

echo "📦 Installing Mac Cleaner dependencies into $VENV_DIR..."
"$VENV_DIR/bin/python" -m pip install --upgrade pip --quiet
"$VENV_DIR/bin/python" -m pip install "fastapi>=0.110,<0.163" "opentelemetry-api<1.46" "uvicorn>=0.27" "pydantic>=2.5" --quiet

echo "🔄 Syncing Mac Cleaner backend to $RUNTIME_BACKEND_DIR/backend..."
rsync -a --delete --exclude='__pycache__' --exclude='*.pyc' "$MAC_CLEANER_SRC/" "$RUNTIME_BACKEND_DIR/backend/"

echo "✅ Python environment ready ($("$VENV_DIR/bin/python" -c 'import fastapi; print("fastapi", fastapi.__version__)'))"
