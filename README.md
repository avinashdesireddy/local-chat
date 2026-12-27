# LocalChat

ChatGPT-style iPhone app. Runs Hugging Face models (MLX 4-bit builds) on-device with
[mlx-swift-lm](https://github.com/ml-explore/mlx-swift-lm). Weights download once on first use, then it works offline.

## Build

1. Install Xcode 26 or later from the App Store (the current `mlx-swift-lm` dependency requires Swift 6.2), then `sudo xcode-select -s /Applications/Xcode.app`.
2. `brew install xcodegen && git clone https://github.com/avinashdesireddy/local-chat.git && cd local-chat && xcodegen`
3. `open LocalChat.xcodeproj`, select the LocalChat target, Signing & Capabilities: choose your Team and set a unique Bundle Identifier.
4. Run on a **physical iPhone** (iPhone 12 Pro or newer, 6 GB RAM or more for the 3B model). The simulator has no usable MLX GPU path.

## Automatic iPhone updates

See [Automatic TestFlight updates](docs/TESTFLIGHT.md) to upload every change merged into `main` to your iPhone through TestFlight.

## Notes
- Models are listed in `ChatViewModel.swift` (`ModelChoice.all`). Any `mlx-community` text model works.
- The `increased-memory-limit` entitlement is required for 1.5B+ models.
