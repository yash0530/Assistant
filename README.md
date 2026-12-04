# Assistant

A **100% native macOS SwiftUI + Liquid Glass** menu bar & desktop super-app that brings live AI coding telemetry, usage/ROI analytics, and Trash-first disk cleanup together into one cohesive macOS experience.

Built modularly around `NavigationSplitView` + native Apple Liquid Glass (`macOS 26+` with graceful `.ultraThinMaterial` support for macOS 14–15) so additional personal tools plug straight into the unified sidebar.

---

## Features

### 1. Menu Bar Telemetry HUD (`NSPopover`)
- Live status & reset timers for **Claude Code**, **Antigravity**, and **Kiro CLI**.
- One-click launch directly into **Usage & ROI** or **Mac Cleaner** inside the desktop window.

### 2. Usage & Value Analytics (`⌘1`) — *Native SwiftUI + Swift Charts*
- Reads local Claude Code, Antigravity, Gemini CLI, Kiro, and LM Studio telemetry directly into a fast local SQLite index (`UsageAnalyticsEngine`).
- Interactive **Swift Charts** stacked trajectory bar charts (`Tokens (M)` / `API Value ($)` × `By Provider` / `By Token Type`) and `SectorMark` Model Share donut with hover tooltips & click-to-filter.
- **Token Anatomy** (non-overlapping `Input`, `Cache Read`, `Cache Write`, `Output`, `Thinking`) and **Subscription vs. API Value** prorated ROI calculator.
- Native SwiftUI `Canvas` **365-Day Activity Heatmap** and sortable 10-column **Model Breakdown** table.
- Native **Pricing & Plans** sheet to customize monthly subscriptions and per-1M token API rates.

### 3. Mac Cleaner (`⌘2`) — *Native SwiftUI + Trash-First Local Service*
- Powered by a loopback-only FastAPI disk analyzer (`Modules/MacCleaner/backend`) with native SwiftUI views matching the exact Liquid Glass design language.
- Scans **Caches**, **Project Clutter** (`node_modules`, `.venv`, `target`, `.build`), **Large Files** (configurable threshold), **App Leftovers**, **Applications**, **Downloads**, and **Space Explorer** drill-down.
- Shows Finder-accurate free & purgeable disk space with live segmented selection strip.
- **Trash-first safety**: Moves selected items to macOS Trash (preserving Finder *Put Back*), and generates explicit `sudo` Terminal commands for root-owned items without ever handling your password.

---

## Quick Start

### Requirements
- **macOS 14.0+** (native Liquid Glass highlights shine on **macOS 26+**)
- **Xcode / Swift 5.9+** (`swift build`)
- **Python 3.9+** (used by the local Mac Cleaner analysis daemon)

### 1. Bootstrap the local Python environment
```bash
make setup
```

### 2. Build & Launch `Assistant.app`
```bash
# Build release bundle & launch menu bar app
make start

# Or launch with the main desktop window open immediately
make open
```

Keyboard shortcuts inside the app:
- `⌘1` — **Usage & ROI**
- `⌘2` — **Disk Overview** (Mac Cleaner)
- `⌘R` — **Refresh / Re-index** active module
- `⌘W` — Close window cleanly back to the menu bar (keeps local services warm)

---

## Architecture

```
Assistant/
├── Package.swift
├── Makefile
├── Sources/Assistant/
│   ├── AssistantApp.swift                  # @main entrypoint & CLI (--dump, --usage-summary, --open)
│   ├── Design/
│   │   └── AssistantDesignSystem.swift     # Shared Liquid Glass tokens, glassCard, GlassMetricTile, Typography
│   ├── Models/
│   │   ├── AssistantRoute.swift            # Unified NavigationSplitView route enum
│   │   ├── LLMStatus.swift                 # Live menu bar telemetry models
│   │   └── MacCleanerModels.swift          # Codable API models & uniqueRemovable deduplication
│   ├── App/
│   │   ├── AppDelegate.swift               # Menu bar item, HUD popover, MainMenu, lifecycle
│   │   ├── MainWindowController.swift      # Single reusable NavigationSplitView NSWindow
│   │   └── TelemetryStore.swift            # Background quota collector
│   ├── Analytics/                          # In-process SQLite indexer, PricingConfig v3 & UsageViewModel
│   ├── Collectors/                         # Local Claude, Antigravity & Kiro collectors
│   ├── Modules/
│   │   ├── MacCleanerServer.swift          # Managed loopback FastAPI process controller
│   │   ├── MacCleanerClient.swift          # Typed async URLSession client (X-Mac-Cleaner CSRF header)
│   │   └── MacCleanerStore.swift           # Observable scan polling, Trash & Space Explorer state
│   └── Views/
│       ├── AssistantRootView.swift         # Unified NavigationSplitView sidebar, canvas & toolbar
│       ├── PopoverHUDView.swift            # Menu bar Liquid Glass HUD
│       ├── LiquidGlassCard.swift           # Popover & card glass surface
│       ├── Usage/                          # Native SwiftUI & Swift Charts Usage & ROI views
│       └── Cleaner/                        # Native SwiftUI Mac Cleaner views, sheets & toasts
├── Resources/
│   ├── Info.plist
│   └── AppIcon.icns
├── Modules/MacCleaner/
│   ├── backend/                            # Trash-first FastAPI disk scanners & Trash/Finder integration
│   └── tests/                              # Backend pytest suite
└── Scripts/
    ├── setup_python.sh
    ├── build_app.sh
    └── generate_icon.swift
```

---

## Privacy & Security
- **100% Local**: Reads only local AI CLI telemetry and local filesystem metadata. Zero cloud telemetry or external calls.
- **Loopback Guarded**: The Mac Cleaner backend binds strictly to `127.0.0.1` with Host validation and custom-header CSRF protection.
- **Trash First**: Removed files go to the macOS Trash first unless you explicitly empty the Trash.

## License
MIT License — see [LICENSE](LICENSE).
