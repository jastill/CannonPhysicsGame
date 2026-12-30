# CannonSiege (CannonPhysicsGame)

[![iOS CI](https://github.com/jastill/CannonPhysicsGame/actions/workflows/ci.yml/badge.svg)](https://github.com/jastill/CannonPhysicsGame/actions/workflows/ci.yml)
[![Release Build](https://github.com/jastill/CannonPhysicsGame/actions/workflows/release.yml/badge.svg)](https://github.com/jastill/CannonPhysicsGame/actions/workflows/release.yml)

**CannonSiege** is an educational 3D iOS artillery physics game built with **SwiftUI** and **SceneKit**. Aim a wheeled siege cannon from a forward-looking gunner view, fire cannonballs with real aerodynamics and rigid-body physics at medieval castles and forts held together by gravity, friction, and articulated multi-link chains, and inspect live **stress ($\sigma$)**, **strain ($\varepsilon$)**, **friction**, **impact impulse**, and **chain tension** on every block.

## Key Features

- **Forward-Looking Artillery View & Aiming**: Sight straight downrange over the cannon barrel. Drag anywhere on screen or use the directional Up/Down/Left/Right aim pad to control pitch (`0°–45°`), yaw (`-35°–+35°`), and muzzle speed (`20–68 m/s`). Switch between **Cannon View**, **Follow Shot**, and **Inspect Castle** (360° orbit + pinch zoom).
- **Real Projectile Physics & Aerodynamics**:
  - Earth gravity ($g = 9.81\text{ m/s}^2$) + per-step quadratic air drag ($\vec{F}_d = -\frac{1}{2}\rho_{\text{air}} C_d A \|\vec{v}_{\text{rel}}\| \vec{v}_{\text{rel}}$) + interactive crosswind.
  - 4 ammunition types (**Cast Iron 48 kg**, **Heavy Granite 75 kg**, **Dense Steel 62 kg**, **Light Hollow 14 kg**) with real mass, radius, drag coefficient, and restitution.
  - Live RK4 **Ballistic Arc** comparing the real drag+wind trajectory against an ideal vacuum parabola.
- **5 Hand-Crafted Castles & Forts with Articulated Chains**:
  1. **Stone Watchtower** — Masonry piers, oak lintel, and a chained hoist counterweight.
  2. **Chain-Bridge Gatehouse** — Twin stone towers with a dual-chained rocking portcullis.
  3. **Swinging Pendulum Fort** — Three heavy chained hanging blocks guarding a brick courtyard.
  4. **Twin-Tower Citadel** — High granite spires linked by a suspended chained oak sky-bridge.
  5. **Grand Siege Fortress** — Curtain walls, multi-tier granite keep, and a chained iron shield.
- **Educational Stress, Strain & Force Inspector**:
  - **Stress ($\sigma$) Heatmap**: Real-time von Mises stress $\sigma_v = \sqrt{\sigma^2 + 3\tau^2}$ combining overburden weight, sliding shear, and collision impact impulse $F = J/\Delta t$.
  - **Strain ($\varepsilon$) Heatmap**: Hooke's Law elastic deformation $\varepsilon = \sigma_v / E$ in microstrain ($\mu\varepsilon$).
  - **3D Force Vectors**: Live arrows for Weight ($m\vec{g}$), Normal Reaction ($\vec{N}$), Friction ($\vec{f}$), Impact Impulse ($\vec{J}$), Chain Tension ($\vec{T}$), Velocity ($\vec{v}$), and Drag ($\vec{F}_d$).
  - **Tap Any Block or Chain**: Inspect live material properties, safety factor, peak impact impulse, and pendulum chain tension $T = m(g + v^2/L)$, with **Slow Motion** (`¼×`, `½×`, `1×`, Pause).

## Quick Start

```bash
git clone https://github.com/jastill/CannonPhysicsGame.git
cd CannonPhysicsGame
brew install xcodegen   # if not already installed
xcodegen generate
open CannonSiege.xcodeproj
```

Select any iOS 17+ Simulator or physical iPhone/iPad in Xcode and press **Run (`⌘R`)**.

## Documentation

- [Physics & Structural Mechanics Model](docs/PHYSICS_MODEL.md) — Equations for RK4 drag ballistics, von Mises stress, Hooke's law strain, friction, brittleness, and chain pendulum tension.
- [TestFlight & App Store Connect Deployment Guide](docs/TESTFLIGHT_APPSTORE_SETUP.md) — Step-by-step Xcode Organizer, GitHub Actions, and CLI upload instructions.
- [App Store Connect Metadata Kit](AppStore/METADATA.md) — Ready-to-paste App Store listing, keywords, age rating, and beta review notes.
- [CI/CD Pipelines & Release Guide](docs/CI_CD.md) — GitHub Actions workflows and automated Simulator testing.
- [Hosted Website (GitHub Pages)](https://jastill.github.io/CannonPhysicsGame/) · [Support](https://jastill.github.io/CannonPhysicsGame/support/) · [Privacy Policy](https://jastill.github.io/CannonPhysicsGame/privacy/)
- [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)
