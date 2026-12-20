# portrait2d · 2D 立绘分层试点（v2.9.1）

本目录是 **分层 PNG 合成/切换试点**，不是自动 Live2D、自动绑骨或 AI 立绘生成器。它做三件事：

1. 校验 `portrait.json` 分层包协议（`portrait_spec.gd`）；
2. 按表情 / 口型 / 眨眼合成透明底立绘（`portrait_composer.gd`）；
3. 提供独立画板（`portrait_panel.gd`）：载入 → 切状态 → 预览 → 导出可移植分层包。

## 包目录与命名

```
<立绘包>/
  portrait.json
  layers/<图层id>.png     # 透明底 PNG；同画布或按 offset 摆放
  fallback.png            # 可选：全缺层时的回退整图
```

`portrait.json` 最小字段：

```json
{
  "contract_version": 1,
  "character_id": "my_portrait",
  "canvas": [768, 960],
  "anchor": [384, 900],
  "layers": [
    {"id": "body", "file": "layers/body.png", "group": "body", "z": 0, "offset": [0, 0], "default_visible": true, "fit_canvas": true},
    {"id": "eye_open_L", "file": "layers/eye_open_L.png", "group": "eye_L", "z": 20, "offset": [300, 380], "default_visible": true, "fit_canvas": false}
  ],
  "expressions": {
    "neutral": {"show": ["eye_open_L"], "hide": []},
    "pain": {"show": ["eye_squint_L", "fx_sweat"], "hide": ["eye_open_L"]}
  },
  "visemes": {"closed": ["mouth_closed"], "A": ["mouth_A"]},
  "blink": {"closed": ["eye_open_L"], "show": ["eye_closed_L"]},
  "fallback_image": "fallback.png",
  "license": "CC-BY-4.0", "author": "作者", "source_url": "https://example.com/source"
}
```

- 已知分组：`body/head/hair_back/hair_front/hair_bangs/eye_L/eye_R/brow/mouth/blush/sweat/tear/outfit/accessory/extra`；未知分组降为 `extra` 并 warning。
- **`fit_canvas` 默认 `false`**：小图层（眼、嘴、汗滴、腮红等）按原始像素尺寸 + `offset` 摆放，不会被拉成整张画布；只有整画布底图/整身层才写 `true`。
- `z` 小的先画，大的后画；同 `z` 按 `id` 稳定排序。
- 缺层不会崩溃：合成跳过并记 `warnings / skipped_layers`；全部可见层都缺时用 `fallback_image`，回退图也会被导出包复制到 `fallback.<ext>`。
- `export_package(spec, base_dir, out_dir, strict=false)` 产物：`portrait.json`（路径已改为包内相对路径）、`layers/*.png`、`fallback.*`、`preview.png`、`credits.txt`、`manifest.json`（含 `preview_saved / used_fallback / missing_layers / copied_layers`）。`strict=true` 时缺任意图层或缺回退图直接拦截。
- 画板 `portrait_panel.gd`：`PortraitPanel.new()` 挂到场景/窗口即可；`load_package(dir)`、切换 `current_expression / current_mouth / current_blink` 后 `refresh_preview()`、`export_layered_package(out_dir)`。真窗证据见 `build/stage_studio/character_studio_v3/v291_evidence/01_portrait_panel_ui.png`。

## 外部工具适配边界与许可

| 来源 | 做法 | 本插件是否直接解析/调用 | 许可提醒 |
|---|---|---|---|
| 手绘 / Krita / Photoshop / Clip Studio | 按上方图层命名导出透明 PNG，再填 `portrait.json` | 只读 PNG + JSON | 作者自留源文件许可 |
| PSD | 先用外部工具（Photoshop/GIMP/Krita 等）按分组导出 PNG | **不解析 PSD** | 遵守所用软件条款 |
| Inochi2D / Inochi Creator | 用其工具导出/烘焙分层 PNG 或按本协议整理图标层；绑定/变形仍在 Inochi2D 内完成 | **不调用 Inochi2D，不读 .inochi2d** | 遵守 Inochi2D 许可（见其仓库） |
| iki | 用 iki 制作绑定与网格变形；本插件只提供分层 PNG 合成 | **不读 .iki 工程** | 遵守 iki 许可 |
| LivePortrait | 用作离线生成/驱动表情的独立工具，导出帧再拆层 | **不调用、不内嵌模型** | 遵守 LivePortrait 代码与权重许可（非商用限制以其 LICENSE 为准） |
| VRoid / 3D 三渲二 | 不在此目录处理；见根目录 `README.md` 与 `AUTHOR_GUIDE.md` 的 3D 角色库说明 | — | 遵守 VRoid 使用条款 |

- 所有合成都本地进行，不上传图片；插件本体不包含上述第三方软件的代码、模型权重或素材。
- 发布商业作品前请填 `license / author / source_url`，保留导出包里的 `credits.txt` 与 `manifest.json`。