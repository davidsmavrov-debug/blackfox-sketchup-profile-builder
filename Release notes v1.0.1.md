# BlackFox Profile Builder for SketchUp 1.0.1

Compatibility and revolve geometry maintenance release.

- Fix the shared-axis duplicate vertex case that caused closed revolved profiles (including CHS, RHS and SHS) to fail or pinch.
- Axis clearance is measured from the innermost transformed profile boundary to the chosen axis, in mm. Zero remains exact when valid. If zero fails and the visible Auto if zero fails option is enabled, use a small positive clearance and report the actual value; enter a positive distance to retain it exactly.
- Strict zero rejects pinched or otherwise invalid closed solids with actionable guidance and rolls back incomplete geometry.
- Preserve the existing public catalog of 10,531 profiles across 83 libraries, source credits, GPL license and existing features.
- 112 new native checks passed on SketchUp 2019 and 2026 on Windows (56 per host), including the exact default 72-segment 90-degree CHS/RHS/SHS; all 10,531 catalog entries and 30 placement-preview checks passed. Other releases and macOS not independently verified.

Install the unencrypted public BlackFox_Profile_Builder_SketchUp_1.0.1.rbz using Extensions > Extension Manager > Install Extension.
