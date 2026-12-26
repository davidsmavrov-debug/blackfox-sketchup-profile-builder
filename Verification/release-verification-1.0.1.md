# SketchUp Profile Builder 1.0.1 regression verification
- Windows native host versions: SketchUp 2019 (19.1.174) and 2026 (26.1.189).
- 41 native revolve/strict-input cases per host, all passing: CHS/RHS/SHS 90 and 360 degrees, profile rotations 0/45/-45, requested zero and 25 mm clearances, connected vertex fans and two faces per edge, closed solid and faceted volume checked. Valid exact zero remains unchanged; automatic clearance is reported only after zero fails. Explicit 25 mm retained within 1e-5 mm. Invalid strict-zero/negative/nonfinite clearance rejects and leaves no entities. Valid axis-edge rectangle remains exactly zero.
- 15 native default-resolution and existing workflow cases per host, all passing. CHS/RHS/SHS 90 degrees at the default 72 segments all retain exact zero; straight, mitered and 3D members and hollow stamps pass.
- 112 new native checks in this edition, zero failures; 30 placement-preview scenarios and JavaScript/Ruby syntax checks pass.
- All 10,531 public profiles in 83 libraries pass complete catalog contour and sweep math; catalog bytes are unchanged from previous release.
- Original 1.0.0 baseline failed 90-degree zero-clearance CHS/RHS/SHS in SketchUp 2026, plus CHS in the partial SketchUp 2019 baseline. Full public modern-host baseline: 18 zero-gap failures, 18 explicit gap passes. See JSON evidence.
