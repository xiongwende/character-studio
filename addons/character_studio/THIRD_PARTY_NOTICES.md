# CharacterStudio · 第三方组件与许可声明（v2.9.1）

> v2.9 新增说明：三渲二 Shader（`bake3d/toon_preset.gd`）、2D 风格预设、影子/立绘合成、组装规范与运行时组件均为本插件自写 GDScript/Shader，未复制第三方代码或素材；外部角色库只读取用户自行提供的 GLB 与 `character.json`，不随插件分发任何外部模型；插件包不捆绑 VRoid 模型/软件。立绘分层协议只做 PNG 合成，不包含 Inochi2D/iki/LivePortrait 的代码或资源。

本文件随插件与发布 zip 一同提供，列清哪些是**外部独立进程工具**、哪些是**思路借鉴**、哪些是**自研**。插件本体（`addons/character_studio/` 下全部 `.gd/.tscn/.cfg/.json/.md` 与随包贴图/角色素材）为《一方水土》项目自研，随工程授权使用。

## 一、外部独立进程工具（默认不随 zip 分发，需按路径放置）

| 工具 | 版本 | 许可 | 插件内调用位置 | 调用方式 | 本地放置路径（相对工程根） | 基线 sha256（Windows x64） | 许可文本 |
|---|---|---|---|---|---|---|---|
| **Sculta**（npm 包 `sculta-3d`） | 0.4.7 | **GPL-3.0-or-later** | `sculta/sculta_bridge.gd`、`core/job_queue.gd` | 只通过 `node.exe tools/sculta/npm/node_modules/sculta-3d/bin/sculta.mjs …` 起**独立进程**；不 import / 不内联其源码，不把其代码打进插件脚本或 zip | `tools/sculta/npm/node_modules/sculta-3d/`（含 `bin/sculta.mjs`、`LICENSE`） | `bin/sculta.mjs`：`3e81e9713c6b24975678a91a17109dc3752e17c792ae3933fd199452f8088db9` | 本地 `tools/sculta/npm/node_modules/sculta-3d/LICENSE`（GPL-3.0，35,149 B） |
| **Hullyeah** | 0.4.0 | **MIT / Apache-2.0 双许可（任选其一）** | `sculta/sculta_bridge.gd`、`core/job_queue.gd` | 只通过 `OS.execute` 起**独立 exe 进程**（`eval --in … --strict -e <pipeline> --glb … --tscn … --render … --json`） | `tools/ecosystem/hullyeah/hullyeah-v0.4.0-windows-x86_64/hullyeah.exe` | `815a1af1fdb79a11d5b805305c57daa8192bc49c9f3bdfc62ee0b84e2564dbf2` | 同目录 `LICENSE`（MIT 正文 + Apache-2.0 声明，1,159 B） |
| **BoneDry** | 0.2.0 | **MIT** | `rig3d/role_rig_bridge.gd`、`core/job_queue.gd`、`sculta/sculta_bridge.gd`（样张） | 只通过 `OS.execute` / 后台线程起**独立 exe 进程**（`eval --strict --in … --out … <script.bd>`）；`role_rig_bridge.gd` 里只保存由插件生成的 `.bd` 脚本文本，不复制其源码 | `tools/ecosystem/bonedry/target/x86_64-pc-windows-msvc/release/bonedry.exe` | `78b1a8374aa6a68ed1916c2692244fa3c2605210a98c7aa05f90379ea17a0769` | 本地 `tools/ecosystem/bonedry/README.md` / `SKILL.md` 说明 MIT；**本地未随附独立 LICENSE 文本**，上游仓库 <https://github.com/wrong-nebula/bonedry>（README 内 `git clone https://github.com/wrong-nebula/bonedry.git`） |
| **Node.js**（运行 Sculta CLI 的宿主） | ≥18（本机实测 v22 系列） | MIT（Node.js 自带 `LICENSE`） | `csToolLocator` / `core/job_queue.gd` | `node.exe <sculta.mjs> …` 独立进程 | `C:/Program Files/nodejs/node.exe`（或环境变量 `CS_NODE_EXE` 指定） | 机器相关，不强制校验 sha256（见 `tools_manifest.json`） | Node.js 安装目录自带 |

> 以上外部工具**默认不塞进发布 zip**（避免把 GPL / 大二进制随插件再分发）；需要时请放到上表路径，或用编辑器顶部【工具自检】核对版本、sha256 与许可文本。核对基线记录在 `addons/character_studio/tools_manifest.json`。
>
> 本机实测 sha256（2026-12-20）：`node.exe`（92,279,112 B）`b3094d0b49f9ad602262a9921551737bb97637c05dd357a06ae98188d7290aa3`；Hullyeah LICENSE `b78937138bd2da079d321aaaf20a252db8d0f99500c38662f92059a0f276df44`；BoneDry README `2ac7654aed45038977ba4f86625e1c1d966f2986aad5d985fc2cf371ab4e5d99`。

## 二、思路借鉴 / 未复制代码

| 项目 | 许可 | 本项目使用方式 |
|---|---|---|
| **Godot Pixel Renderer**（Godot 4 像素风 3D 插件） | MIT | `bake3d/sprite_baker.gd` 的 `style="pixel"` 借鉴其“低分辨率渲染 + 关闭抗锯齿 + 最近邻放大”的**思路**，用自写 GDScript 实现：视图尺寸 = 单格 / 6、关 MSAA/FXAA、`TEXTURE_FILTER_NEAREST` 放大到单格；**未复制其 shader 代码**，未实现调色板量化 / Bayer 抖动 / 法线描边（如实边界）。 |
| **Blender Sprite Sheet Exporter / Sprite Sage / Aseprite Wizard / Sprite Builder**等 | 各自商业或开源许可 | 仅做过产品功能调研，**未取用其代码或素材**；本项目烘焙/图集/导出为自研。 |
| **PixelLathe / AssetPlacer / Blender / Jolteon** | — | 本版**不引入、不依赖**（不买付费插件、不接 Jolteon、不做 Blender/高模）。 |

## 三、自研部分

- `addons/character_studio/**` 全部 GDScript 插件逻辑与 `.tscn` 面板：角色工坊、舞台工坊（程序化云溪主街 + 模块库）、资源包·提示词库（一二级目录）、建模·烘焙工坊（Sculta/Hullyeah/BoneDry 桥、真骨骼烘焙器、SpriteFrames 导出、队列、历史回退、工具自检）。
- `tools/character-studio/**` 独立工程与 `tools/rig_gen.py` 造像工坊。
- 随包贴图、角色厚涂立绘、序列帧、舞台 GLB 等素材：项目自绘或由上述独立工具生成，随《一方水土》工程授权使用。

## 四、分发注意

1. 若把 Sculta 与插件放在同一分发包内，请保留其 GPL-3.0 许可文本并自行评估 GPL 合规（本项目默认做法是**分开放置、仅独立进程调用**）。
2. 若修改并分发 BoneDry / Hullyeah，请遵守各自 MIT（及 Apache-2.0）条款保留版权与许可声明。
3. 本插件的 `style="pixel"` 为自写实现，未搬运第三方 shader；如未来并入 Godot Pixel Renderer 代码，请在此文件补充原作者版权行与仓库链接。