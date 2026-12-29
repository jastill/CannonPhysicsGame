## Summary
<!-- Describe what this PR changes and why -->

## Category
- [ ] Physics / Structural Mechanics (`BallisticsCalculator`, `StructuralPhysicsEngine`)
- [ ] 3D Scene / Castles / Chains (`CannonRig`, `StructureBuilder`, `SiegeSceneController`)
- [ ] UI / Educational HUD (`Views/`)
- [ ] CI/CD / Docs / Tooling

## Verification Checklist
- [ ] `xcodegen generate` run if files or targets changed
- [ ] `CannonSiegeTests` passes locally on iOS Simulator (including zero-interpenetration check across all levels)
- [ ] Tested HUD layout in both **Portrait** and **Landscape** orientations
- [ ] No new compiler warnings or SwiftLint errors
- [ ] Updated documentation (`README.md` or `docs/PHYSICS_MODEL.md`) if physics formulas or controls changed
