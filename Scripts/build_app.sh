#!/bin/bash
set -euo pipefail

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )/.." && pwd )"
cd "$DIR"

APP_NAME="Assistant"
BUILD_DIR="$DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"

if [ ! -f "$DIR/Resources/AppIcon.icns" ]; then
    echo "🎨 Generating AppIcon.icns..."
    swift "$DIR/Scripts/generate_icon.swift" "$DIR/Resources/AppIcon.icns"
fi

echo "🔨 Building $APP_NAME (Release)..."
swift build -c release

echo "📦 Packaging $APP_NAME.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$DIR/.build/release/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
if [ -f "$DIR/Resources/AppIcon.icns" ]; then
    cp "$DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

rm -rf "$APP_BUNDLE/Contents/Resources/MacCleaner"
mkdir -p "$APP_BUNDLE/Contents/Resources/MacCleaner"
cp -R "$DIR/Modules/MacCleaner/backend" "$APP_BUNDLE/Contents/Resources/MacCleaner/backend"
find "$APP_BUNDLE/Contents/Resources/MacCleaner" -name "__pycache__" -type d -exec rm -rf {} + 2>/dev/null || true
find "$APP_BUNDLE/Contents/Resources/MacCleaner" -name "*.pyc" -type f -delete 2>/dev/null || true

APP_SUPPORT_BACKEND="$HOME/Library/Application Support/Assistant/MacCleaner"
mkdir -p "$APP_SUPPORT_BACKEND"
rsync -a --delete --exclude='__pycache__' --exclude='*.pyc' "$DIR/Modules/MacCleaner/backend/" "$APP_SUPPORT_BACKEND/backend/"

echo "✍️  Codesigning $APP_NAME.app with ad-hoc identity..."
codesign -s - --force --deep "$APP_BUNDLE" 2>/dev/null || true

echo "✅ Successfully built $APP_BUNDLE"
echo "🚀 To launch, run: open \"$APP_BUNDLE\""
