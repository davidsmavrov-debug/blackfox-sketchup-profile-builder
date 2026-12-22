# Release verification — SketchUp 2026 Windows (26.1.189)
- 10,531 profiles / 83 standardized libraries; all contour and straight sweep math passed.
- Native geometry: 249 straight member specimens (three per library), three sweep paths, a hollow stamp and a hollow revolve; 254 passed, zero failures.
- Live interface: About shows 10,531 profiles and 83 libraries; profile previews, placement marker, and native Measurements coordinate entry confirmed. A two-meter CHS solid was created from [0,0,0] and <2m,0,0>, then undone.
- 30 placement-preview scenarios (ten anchors with rotation, mirror, scale, and offsets) passed.
- All Ruby and JavaScript syntax checks passed.
- Unencrypted RBZ packaging: 13 allowlisted files, with no external runtime dependencies.
- SketchUp 2026 on Windows tested. Older releases and macOS not independently tested.