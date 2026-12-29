# Contributing to CannonSiege (CannonPhysicsGame)

Thank you for your interest in contributing to **CannonSiege**! This project blends fun 3D siege destruction with accurate, inspectable structural mechanics and projectile ballistics.

## Prerequisites

- macOS with **Xcode 16+** (iOS 17+ SDK)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- [SwiftLint](https://github.com/realm/SwiftLint) (optional, matches CI): `brew install swiftlint`

## Local Setup

```bash
git clone https://github.com/jastill/CannonPhysicsGame.git
cd CannonPhysicsGame
xcodegen generate
open CannonSiege.xcodeproj
```

## Running Tests from the Command Line

```bash
xcodebuild test \
  -project CannonSiege.xcodeproj \
  -scheme CannonSiege \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

## Adding a New Castle or Fort

1. Add a new generator method in `CannonSiege/Models/LevelDefinition.swift` and append it to `LevelDefinition.allLevels`.
2. Stack masonry blocks bottom-up (`y = baseY + (tier + 0.5) * blockHeight`) with zero overlap.
3. Attach hanging blocks using `ChainSpec` (each chain builds articulated `SCNPhysicsBallSocketJoint` links automatically).
4. Run `PhysicsEngineTests.testAllLevelsHaveZeroInitialBlockInterpenetration()` to verify there are no overlapping bounding boxes that could cause spawn jitter.

## Code Quality & Pull Requests

- Keep `project.yml` as the source of truth for targets and build settings (run `xcodegen generate` after adding or removing files).
- Add unit tests in `CannonSiegeTests/PhysicsEngineTests.swift` for any new physics equation, material, projectile, or level geometry.
- Open a pull request against `main` using the PR template and ensure all **iOS CI** checks pass.
