# BlackFox Profile Builder · SketchUp 1.0.1

A free, open-source Ruby extension for SketchUp. No account, network, subscription, payment or separate runtime required.

## Install (Windows/macOS)

1. Open SketchUp. In **Extensions → Extension Manager**, choose **Install Extension** and select [BlackFox_Profile_Builder_SketchUp_1.0.1.rbz](https://github.com/davidsmavrov-debug/blackfox-sketchup-profile-builder/releases/tag/v1.0.1).
2. Open **Extensions → Profile Builder** or its I-section toolbar command.
3. On first launch the catalog opens at Europe · CHS-CF, CHS 21.3x1.5. The dialog remembers its working settings while SketchUp stays open.

The extension uses the native Ruby API and HtmlDialog (SketchUp 2017+). Modern SketchUp 2022+ uses EntitiesBuilder; the legacy construction branch targets older Ruby API versions. Native geometry tested on SketchUp 2019 (19.1.174) and SketchUp 2026 (26.1.189), both on Windows. Other target releases and macOS have not been independently tested.

## Build and edit

- Select a library and profile; use the live cross-section preview. Its orange dot marks the placement/path origin, including changes to the anchor, rotation, mirroring, and offsets. All dimensions in the dialog are millimetres and converted to SketchUp's internal inches, regardless of model display units.
- **Pick two points:** click start and end to build immediately. You can also type absolute coordinates such as `[0,0,0]`, relative coordinates such as `<2m,0,0>`, or an exact length in Measurements; press Enter to accept each entry. Right/Left/Up lock red/green/blue axes; Down clears the lock; Esc cancels. **Build on selection:** select connected native edges (or an arc/curve). **Build straight:** along active context X from origin.
- Closed profiles produce native SketchUp face/edge groups with cap holes; closed paths are supported. Open profiles create open surfaces rather than fake solids. Curved outlines are segmented as SketchUp requires; smooth seams can be hardened or softened from the Members tab without entering the group.
- Set placement point, scale, dimensions, offset, rotation, tag, material, and mark. Stamp or revolve around an axis. Use positive radial clearance for profiles that would pinch or intersect the axis.
- Use Members to read/apply a selected member's settings, replace the path, extend/shorten or split it. Native group axes follow the first segment; group geometry is scaled internally for SketchUp's small-face tolerance without changing physical finished dimensions.
- Assemblies build rails and repeat native SKP components along a selected chain; recipes can be saved and loaded. Quantities report length, actual native surface area/volume, calculated mass and cost, with CSV export.
- Save a selected planar face to a custom JSON library; register/remove local custom files. Library registrations persist between sessions. Custom libraries do not change the bundled catalog.

## Build from source

Zip the contents of the Source directory (the root Ruby loader and its identically named support folder) and give the ZIP the .rbz extension. Install the RBZ with Extension Manager. Fork and modify the code under GPL-3.0-only; preserve the data-source notices.

## Catalog and rights

10,531 profiles across 83 libraries, identical to the final IngeTrazo public catalog. Documented geometric reference data and applicable source and license notices are included. Independently generated CAD outlines are not certified structural design data. Verify nominal dimensions, tolerances, material and suitability against the applicable standard. The software is GPL-3.0-only; independent catalog data is governed by its accompanying notices.

**MetalGuide terms of use (checked 24 December 2026):** [MetalGuide's GOST catalog](https://metalguide.ru/sortament) identifies its tables as numeric values from the underlying standards. We used nominal dimensional values and reference areas/masses to generate new CAD outlines; we did not copy the site's drawings, text, layout or software. The pages inspected, including the site's [published privacy-policy draft](https://metalguide.ru/politika-konfidencialnosti), did not disclose an explicit licence or redistribution terms for the compiled tables. No permission or open-data licence for MetalGuide's compilation is claimed. We will comply with valid rights-holder removal requests. The GPL licence covers BlackFox's original code and contributions, not third-party rights; the GOST standard references and MetalGuide attribution are retained in the accompanying `Standardized SOURCES.md`.

## Verification

- All 10,531 catalog entries passed contour and sweep math. 254 real SketchUp native geometry cases passed, with zero failures. A precision two-point build was verified in the live public UI. See Verification/ for test scripts and logs.

Created by David Mavrov, with development assistance from ChatGPT (OpenAI). Version 1.0.1.


### Revolve axis clearance (1.0.1)
Axis clearance is the nonnegative distance from the innermost transformed section boundary to the chosen axis, in millimetres. Zero is retained when it creates a valid solid. With Auto if zero fails enabled (default), a failed zero-clearance closed section is retried using a small positive clearance; the actual value is reported after creation. Enter a positive distance to keep the specified dimension exactly, or disable Auto if zero fails to require strict zero. No broken or pinched closed solid is retained.

1.0.1 validation: 56 new native cases per host on both SketchUp 2019 and 2026, including default 72-segment 90-degree CHS/RHS/SHS, closed-solid and clearance checks, and existing straight/path/stamp smoke tests. All passed.
