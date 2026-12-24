# Vendored UI packages

Copied from [anomalyco/blood](https://github.com/anomalyco/blood) at commit
`cad111e0f15dcb617db9cff557d4cb79766847c2`: `pkg/abi`, `pkg/ui` and its sub-packages
`authority`, `doc`, `handoff`, `render_plan`, `tokens`. MIT licensed, as upstream; the
upstream notice is in `vendor/LICENSE` (Copyright (c) 2026 Anomaly).

Local changes in this fork:

- `package.blood` batch paths point at `vendor/` instead of `pkg/`, and the packages' own test
  batches and `test_deps` are dropped (the fork runs Leech's tests, not the UI library's).
- `ui/linux/wgpu_linux.c`, `ui/linux/shell_linux.c`, `ui/linux/ui_linux.h`:
  custom fragment material slots for the Linux wgpu backend. `ui_gpu_register_material`
  compiles a WGSL fragment entry point appended to the quad prelude and draws it with the
  quad vertex stage, the frame bind layout and premultiplied source-over blending;
  `QuadInst.kind == 64 + slot` selects it (the counterpart of `blood_mac_register_material`
  and `UI_QUAD_MATERIAL_BASE` on macOS). `blood_linux_register_material` exposes it to Blood.
