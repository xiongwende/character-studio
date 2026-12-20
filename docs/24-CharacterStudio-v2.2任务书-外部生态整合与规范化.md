# 24 · CharacterStudio 下一阶段任务书（草案）

**主题**：外部生态整合、能力补齐、插件规范化 / 模块化 / 正规化  
**版本目标**：v2.2.0（功能与整合）→ v3.0.0（规范化收口，可选合并为一个版本发布）  
**基线**：`<工程根>` CharacterStudio v2.1.0（2026-12-20 已验收通过 69/69 实窗测试）  
**状态**：任务书草案，等确认后开工；本文件只做规划，尚未改任何代码。

---

## 一、目标与优先级原则

按用户 2026-12-20 的口述整理，下一阶段按以下优先级执行：

1. **先看网上有没有其他大佬写得好、能用的现成插件/工具**。有的话，优先直接整合进我们的插件（"把他的杂合在一起"），不重复造轮子。评价标准：质量好、性能好、维护活、许可允许、和 Godot 4.8 能跑。
2. **没有合适现成的，再自己慢慢做**，但要做扎实、可验证。
3. **插件最后要做规范化、模块化、正规化**：每个目录、每个脚本、每个数据文件都应该有明确职责与边界，不是"能跑就行"的堆叠。
4. **下一份任务书就是这份**——把需要补的东西一次列全，分优先级、验收和风险。

三条铁律（沿用前序约定）：

- 不改主游戏 `src/**`、`scenes/**`、`data/**` 与既有 C# 测试；主工程回归 `tools\build-and-test.cmd` 必须保持 574 通过 / 0 失败。
- 付费 / 闭源插件的代码**不直接合入**，只借鉴产品设计；GPL 工具（Sculta、Sprite Sage 等）只做独立进程调用，不并入 `addons/character_studio`；MIT/Apache 代码若搬入，保留原作者版权与许可声明。
- 动代码前先备份到 `<工作区>\备份\<日期_事项>\` 与 `E:\elin_backup\` 并在两份 README 登记"防什么"；整个项目完成后随备份总目录整体删除。

---

## 二、网上调研结论（2026-12-20 查证）

### 2.1 候选工具总表

| 项目 | 来源 / 许可 / 体量 | 能力 | 能否直接用 | 结论 |
|---|---|---|---|---|
| **PixelLathe**（Zlatko69） | itch.io，**付费 $9.99**，闭源；Godot 4.3+ 编辑器插件，Compatibility 渲染器测试 | 3D 模型（.glb/.gltf/.tscn/.scn）→ 4/8 方向像素精灵；每个 AnimationPlayer clip 自动变帧；单格 32–128px；6 套调色板 / 抖动 / 描边；自动取景 Auto-fit、8192px 尺寸保护；导出 PNG 图集 + JSON（pivot / godot_offset）+ **可直接用的 SpriteFrames `.tres`**（`walk_N` 等）+ 可选单帧 PNG；同输入同输出 | 不能直接合入：付费闭源、纯像素风且尺寸偏小（32–128px），与我们要的 192×288 厚涂 2.5D 不符 | **不购买、不合并**；**借鉴产品设计**：SpriteFrames `.tres` 导出、JSON 锚点字段、Auto-fit、8192 保护、4/8 方向、确定性输出 |
| **Godot Pixel Renderer**（原名 Godot Pixel Studio，bukkbeek） | GitHub `bukkbeek/GodotPixelRenderer`，**MIT**，825 星，v1.3（2026-04）| Godot 4.4+（v1.3 升到 4.6）独立桌面程序，GDScript + GDShader；载入 GLB/GLTF，按帧范围 / 1–120 FPS / 分辨率导出透明 PNG 序列（SubViewport 抓帧）；正交相机；像素化 8–800 px、2–32 色量化、抖动、描边、Sobel 边缘、HSV 后处理；**可同时导出法线 / 高光贴图** | 不是编辑器插件，是独立应用；整体运行需要另开一个工程；MIT 允许把代码合入我们的插件（保留声明） | **择优合入**：只把它的 MIT 像素化 shader / 法线贴图导出思路改写成我们「烘焙器」的可选 `style="pixel"` 模式；不内嵌整个程序。默认仍是厚涂 2.5D |
| **Sprite Sage**（keystoneintelligence） | itch.io，**GPLv3**，开源 Windows x64 桌面程序，v0.2.0 | 动画 GLB → 透明 2D 序列帧；帧时长 / 循环编辑；导出 PNG 图集 + **Godot 4 `.tscn` / `.tres`**；主界面偏 AI 精灵工作台（本地 Qwen / OpenAI 可选项） | 大型独立工作区，不是 Godot 插件；GPL 只能独立进程使用；对静态无骨骼模型不能凭空生成走路 | **不采用为依赖**；只把它当「Godot 4 `.tres` / `.tscn` 导出」的格式参考 |
| **Blender 系精灵烘焙**：Sprite Sheet Generator 2.0.0（Blender Extensions，GPL-3.0，Blender 3.6+）、KODOGEEK Sprite Baker（$6.99）、Pixel Sprite Baker（seo-tom，$12） | Blender 扩展 / itch.io | 3D 动画 → 多方向图集 + Godot SpriteFrames；支持多动画、固定照明、自动尺寸、去闪烁等 | 都要安装并运行 Blender；付费插件不能搬代码；本机目前也不以 Blender 为管线主工具 | **本轮不引入 Blender 依赖**；只借鉴「同一调色板、自动取景、去掉重复首尾帧（循环去重）」等思路 |
| **Scene2Sprite**（LudiDorici） | Godot Asset Library / GitHub，MIT | 录制动动画场景为单张 PNG 精灵图 | 只出 PNG，无四向 / 动作 / 图集 / SpriteFrames 契约；年代偏 Godot 3 | **不采用** |
| **ProtonScatter**（HungryProton/scatter） | GitHub，MIT，3,059 星，2026-09 仍在更新 | Godot 4 程序化散布道具 / 植被（非破坏性修改器栈） | 功能强但对我们只是「把 4 件手工 GLB 摆进固定街景」来说过重 | **舞台模块库不采用它**，自研轻量摆放；以后要大面积撒树石再评估 |
| **AssetPlacer**（CookieBadger） | itch.io，付费（有旧 Demo） | Godot 4 关卡摆放 | 付费、闭源 | **不采用** |
| **Aseprite Wizard**（viniciusgerevini） | GitHub，MIT，1,415 星 | 导入 Aseprite 动画为 SpriteFrames / AnimationPlayer | 解决的是 2D 素材导入，不是 3D 烘焙 | **不相关，不采用** |
| **BoneDry 0.2.0**（wrong-nebula，本地已有） | `tools/ecosystem/bonedry/`，**MIT**，GitHub 177 星，2026-12-14 更新 | 纯 Rust 无头绑定/动画：`load("*.glb")`、`biped_rig`、`bind_skin(mesh=..., res=48, mode="cor")`、`walk_cycle / run_cycle / idle_breathe`、`pack_clips`、`retarget`（3D→3D、3D→2D）；导出 `.glb`、**`.godot.glb`**（Godot 4 Y-up、人形 SkeletonProfile、`-loop` clip 命名）、**`.godot2d.tscn`**（Skeleton2D + Polygon2D + AnimationPlayer）、**`.spritesheet.png` + `.atlas.json`**、`.godot.tscn`（AnimationTree）、`.spine.json` 等 | **已经在本机，不用再下载**；之前只用了它的 `biped_walk.bd` 样张，没吃透「把已有网格绑到骨架上」这条线 | **真骨骼行走的首选试验路线（P0）**。先验证「中模 GLB → biped_rig → bind_skin → walk/run → `.godot.glb` → 我们的烘焙器读 AnimationPlayer 逐帧实拍」；不行再走自研绑骨（Plan B） |

### 2.2 调研一句话结论

- 市面上**没有找到**「免费开源、Godot 4 编辑器插件、开箱即用、直接烘 4 向 2.5D 厚涂角色 + 输出 SpriteFrames」的完整替代品。
- 最接近的 **PixelLathe** 是付费闭源且只做小尺寸像素风，不能合并；**Godot Pixel Renderer** 是 MIT 开源但为独立像素工具，可取它的 shader / 法线导出；**Sprite Sage** 是 GPL 独立程序，只能当格式参考。
- 真正能"拿来就用"的是我们本机已经有的 **BoneDry 0.2.0（MIT）** 和 **Hullyeah（已接入）**；真骨骼线的关键是用 BoneDry 把现有静态中模绑起来并导出带动画 GLB，再由我们的烘焙器实拍——这是本轮最有价值的外部整合点。
- 其余（SpriteFrames `.tres`、AnimatedSprite2D 场景、批量队列、舞台模块库、参数面板、资产对比、规范化）需要我们自己写，但可以按 PixelLathe / Godot Pixel Renderer 已验证的产品设计来做，少走弯路。

---

## 三、下一版工作范围（用户点名 + 我补充）

### WP1 · 真骨骼行走 / 动画烘焙（P0，最高优先）

**问题**：v2.1 的烘焙器只能拍静态中模，`walk/run` 是整体起伏 + 轻摆的程序化步态，不是真正迈腿。

**路线 A（首选，先试外部现成工具）**：用本地已有 BoneDry 0.2.0：

1. 把 `rig_gen.py export-mesh` 的中模（阿禾/顾婶）增加一个 GLB 导出（或把 Godot 里 `ArrayMesh` 保存为 GLB），得到 `ahe.glb` / `res_gu.glb`。
2. BoneDry 脚本试验：`mesh = load("ahe.glb")` → `rig = biped_rig("hero", res=36, mode="cor")` → `bind_skin(mesh=..., res=48, mode="cor")` → `animate(...) | walk_cycle(...)` / `run_cycle` / `idle_breathe` → `pack_clips([...])` → 导出 `.godot.glb`（或 `.glb`）。
3. 把导出的带动画 GLB 喂给 `sprite_baker.gd`：自动发现 `AnimationPlayer` 与 clip 列表；按动作名映射（idle/walk/run，或自定义）；逐帧 `seek(t, update=true)` 后实拍四向，走现有透明底 SubViewport 管线。
4. 如实标注：manifest `motion_mode = "skeletal_animation:<clip>"`，只有真骨骼 clip 才允许写骨骼模式；静态中模仍走旧的 `static_mesh_procedural_bob_sway`，不混写。

**路线 B（兜底，自研绑骨）**：若 BoneDry 对 Q 版大头比例自动蒙皮效果差（头身比、手臂/袖子分离、发髻等），在 `rig_gen.py` 里给参数化中模直接加骨架（头、颈、躯干、上下臂、拳、大腿、小腿、脚），按部件生成权重并导出带骨架的 GLB / Godot 场景；行走姿态可用 BoneDry 的 `walk_cycle` 或自写关键帧。因为中模本来就是按部件拼的，这条路可控性更高但工作量大一些。

**路线 C（备选，不优先）**：BoneDry 自带 2D 管线（`biped_2d` / `project_2d` / `.godot2d.tscn` / `.spritesheet.png + .atlas.json`）可直接导出 2D 骨骼动画；风格与现有厚涂 2.5D 不一致，除非 A/B 都失败，不把它当主产物。

**验收**：

- 阿禾、顾婶至少各有 idle / walk / run 三段由真实骨骼驱动的序列帧；肉眼可见四肢摆动，不再只是整体晃动；
- `manifest.json` 如实写 `motion_mode`，UI 上明确标「真骨骼」或「静态程序化」；
- 旧的程序化烘焙路径仍可用于无骨骼 GLB，不回归。

### WP2 · Godot 即用导出（P0）

现在只出 PNG + JSON；游戏中还要手动建 SpriteFrames。下一版自动产出：

- `res://build/stage_studio/sprite_bake/<role>/<role>.tres`：`SpriteFrames` 资源，动画名统一为 `idle_down / idle_left / idle_right / idle_up / walk_down … / run_up`（可按需加 8 方向 `_N/_NE/…`），每帧 `AtlasTexture` 指向四向图集，`duration = 1 / fps`，循环动作 `loop=true`；
- `res://build/stage_studio/sprite_bake/<role>/<role>_preview.tscn`：一个 `AnimatedSprite2D` 预览场景，直接挂该 `SpriteFrames`，可在 Godot 里直接运行看四向切换；
- `frames_meta.json`：单格尺寸、锚点、每动作每帧的 `AtlasTexture` 区域、`pivot`、`godot_offset`（参考 PixelLathe 的 JSON 字段，便于外部导入器读取）；
- 保留现有 `down/up/left/right.png`、横条、单帧、`still.png`、`walk_preview.png` 不变，避免破坏旧脚本；
- **不依赖第三方插件**，用 Godot 自带 `SpriteFrames` / `AtlasTexture` / `ResourceSaver` 生成，约 100–150 行 GDScript，易测。

**验收**：`ResourceLoader.load(<role>.tres)` 成功；`AnimatedSprite2D.play("walk_down")` 能播；帧数、fps、循环、锚点与 manifest 一致；旧目录文件仍存在。

### WP3 · 批量任务队列（P1）

- 面板增加「任务队列」：可一次加入多个角色（阿禾/顾婶/…）的烘焙、多个 Sculta 模板（生成 + 四视图 + Hullyeah + 写槽）；
- 串行执行，逐项显示：项目名、状态（等待/运行/成功/失败）、进度（当前步/总步或当前帧/总帧）、耗时、日志尾行；
- 失败隔离：一项失败不阻断后续项，队列结束给汇总报告 `build/stage_studio/jobs/<时间戳>.json`（每项 ok/error/产物路径/sha256）；
- 长任务不卡编辑器：外部队列在等待帧之间 `await`，按钮忙碌禁用；取消=当前项结束后停止；
- 一个统一的 `core/job_queue.gd`，未来所有耗时动作（Sculta/Hullyeah/BoneDry/烘焙/打包）都走它，不再各自为政。

### WP4 · 舞台模块库（P1）

- 新建 `stage/module_library.gd`：扫描 `assets/art/stage/models/*.glb` + `assets/art/stage/manifest.json` 的模型条目，列出可摆放模块（云溪铺面、檐下红灯笼、青石牌坊、云溪茶摊）；
- 布局配置 `stage/presets/modules_default.json`：每项 `{id, model, x, y, z, yaw_deg, scale, show, physics}`；`stage_world.gd` 在 `build()` 时读取并在 `Modules` 分组实例化 GLB；
- 面板加「模块」显示开关与重新加载；若模块 GLB 不存在，保持现有程序化铺面兜底；
- 可选物理：若 `build/stage_studio/sculta/exports/<id>_collision.tscn` 或模块自带碰撞存在，实例化其 `StaticBody3D`；
- 导出的 PNG / `.tscn` 自然包含已启用模块；不改主游戏；
- 不在本轮做 3D 拖拽 gizmo（工作量大、收益低）；先做预设 + 面板开关 + 偏移/朝向参数，拖拽留作以后。

### WP5 · 烘焙参数与可选风格（P1）

- 新面板参数：单格尺寸（默认 192×288，预设 256×384 / 128×192）、帧率、每动作帧数（或按动画时长采样）、方向 4 / 8、动作勾选、相机俯仰/尺寸、边距、主光强度；全部有默认值，旧输出规格默认不变；
- **Auto-fit**（借鉴 PixelLathe）：扫所有帧的 alpha 包围盒，若贴到单格边缘则自动缩小相机重拍一次；**8192px 尺寸保护**：图集超限时红字拒绝导出；
- **循环去重**（借鉴 Pixel Baker 思路）：若动作循环且最后一帧与第一帧像素一致，自动丢弃重复尾帧，并在 manifest 注明；
- **可选 `style="pixel"`**：合入并改写 Godot Pixel Renderer（MIT）的像素化 / 抖动 / 描边 shader（保留 MIT 版权声明，写入 `THIRD_PARTY_NOTICES.md`）；默认 `style="painted"` 不变；
- 法线 / 高光贴图导出（同样借鉴 MIT 项目）作为 P2 可选，不阻塞主线。

### WP6 · 资产对比与回退（P1）

- `install_stage_model()` 覆盖已有 GLB 前，先把旧文件复制到 `build/stage_studio/model_history/<name>/<时间戳>.glb`，并把历史条目写进 `assets/art/stage/manifest.json`（或同目录 `history.json`）；
- 面板显示「当前版本 vs 上一版本」：渲染缩略图、三角面、材质数、字节数、sha256 前 12 位；提供【回退上一版】按钮（只动 `assets/art/stage/models/` 与 manifest，不动 `<工作区>\备份` 的全工程快照）；
- 对烘焙产物（`sprite_bake/<role>/`）同理保留上一版 `manifest.json` 关键读数对比。

### WP7 · 插件规范化 / 模块化 / 正规化（P1，收尾必做）

这是用户明确点名的"最后生成完了之后"要做的正规化。目标不是重写，而是把已经长出来的 4 个页签 + 外部工具桥收成有规矩的工程。

#### 7.1 目标目录结构（建议）

```
addons/character_studio/
├─ plugin.cfg / plugin.gd        # 只负责注册、挂主屏、加菜单
├─ core/                         # 基础设施，不含 UI，任何模块可用
│  ├─ paths.gd                   # 统一一切路径常量（插件目录/外部槽/输出目录/历史目录）
│  ├─ tool_locator.gd            # Node / Sculta / Hullyeah / BoneDry 定位、版本、许可检查
│  ├─ process_runner.gd          # 统一子进程：参数数组、超时、退出码、日志、stdout/stderr
│  ├─ job_queue.gd               # 串行任务队列 + 进度 + 取消 + 汇总
│  ├─ manifest_io.gd             # manifest schema、sha256、原子写、版本迁移
│  ├─ result.gd                  # 统一返回 {ok, code, message, data, log}
│  └─ settings.gd                # 工具路径覆盖、输出根、默认规格（user://）
├─ shell/                        # 主壳：workshop_root.gd（只做页签/主题/状态条/信号总线）
├─ modules/
│  ├─ roles/                     # 角色工坊：旧动作台 + 3D 预览 + 中模桥
│  ├─ stage/                     # 舞台工坊：stage_world/lighting/materials/preset + 模块库
│  ├─ artpack/                   # 资源包·提示词：asset_validate/pack_store/prompt_store
│  ├─ modeling/                  # Sculta 建模：bridge/templates/四视图/Hullyeah/写槽
│  └─ baking/                    # 3D→2D 烘焙：sprite_baker + 动画源 + SpriteFrames 导出 + shader
├─ shared/                       # 公共 UI 小件（样式工厂、日志框、进度条、图片预览）
├─ roles/ templates/ sheets/     # 随插件数据（保持原路径，兼容旧测试）
└─ tests/
   ├─ unit/                      # 纯逻辑：manifest、路径、解析、SpriteFrames 组装
   ├─ integration/               # Sculta/Hullyeah/BoneDry/烘焙端到端（带真实窗）
   └─ fixtures/                  # 测试用输入，不依赖 assets/art/stage 真实槽
```

**迁移策略**：为不破旧测试，v2.2 先新增 `core/` 并让各模块改用它；物理搬目录放到 v3.0，并保留旧路径的薄封装或同步更新 `compile_check.gd` / 两个 capture 测试。每步绿灯才继续。

#### 7.2 模块契约（统一接口）

每个页签模块实现同一套契约，主壳只认契约、不直接摸对方子节点：

- `build_ui() -> Control`（懒加载）
- `activate()` / `deactivate()`（例如角色 3D 预览只在激活时 `UPDATE_ALWAYS`）
- `refresh()`
- 信号 `status_message(text: String, is_error: bool)`、`assets_changed`、`job_started(job)`、`job_finished(report)`
- 对外能力通过 `get_*_api()` 或 `core` 服务暴露；跨模块动作（例如「烘焙完回填角色槽」「建模写槽后舞台刷新」）走主壳的总线信号，不直接引用对方变量。

#### 7.3 工程规矩

- **单一版本源**：版本号只写在 `plugin.cfg`；`workshop_root.gd` 运行时读 `plugin.cfg`，`tools/package_character_studio.py` 也读它，不许三处手改。
- **单一路径源**：所有 `res://build/stage_studio/...`、`res://assets/art/stage/...` 从 `core/paths.gd` 取；模块里禁止再写死路径字符串。
- **统一返回与错误码**：所有桥函数返回 `{ok, code, message, data, log}`；`code` 用稳定英文（如 `tool_missing`、`sculta_failed`、`hullyeah_failed`、`bake_missing_source`、`sheet_too_large`），`message` 是人话，UI 直接显示并给下一步动作。
- **原子写与临时文件**：先写 `.tmp` 再改名；任务结束清掉 `tmp/`；不再把测试中间产物混进交付目录。
- **许可合规**：新增 `THIRD_PARTY_NOTICES.md`：Sculta（GPL-3.0，仅外部进程）、Hullyeah（MIT/Apache-2.0）、BoneDry（MIT）、Godot Pixel Renderer（MIT，若搬 shader 则保留原版权行 + 链接）、Godot（MIT）；`README.md` 写明哪些是外部工具、哪些是自研。
- **测试分层与隔离**：把现有大捕获脚本拆成「可重复单元测试 + 真实窗集成测试」；`--mode logic` 不再要求人工临时移 `assets/art/stage`，改由测试内设置临时外部槽根（环境变量或 `core/paths.gd` 可覆盖）跑完自动清理。
- **文档同步清单**：每次发版必须同步 `plugin.cfg`、`CHANGELOG.md`、`README.md`、`docs/21`、`docs/23/24`、`项目文档.md`、备份 README；打包脚本打新 zip 并校验包内无绝对路径。

### WP8 · 打包、文档、备份（P1）

- `tools/package_character_studio.py` 的 `VERSION` 改为读 `plugin.cfg`；保留 `LEGACY_V1_VERSION` 兼容旧测试；
- 打出 `dist/character-studio-v2.2.0.zip`（或最终版本号），并在包内附 `docs/23`、`docs/24`、`THIRD_PARTY_NOTICES.md`；外部工具（Sculta/Hullyeah/BoneDry）是否随包：**默认不把 GPL/大二进制塞进 zip**，在 README 列下载/放置路径与校验值；
- 同步更新 `docs/21`、`docs/12`、`项目文档.md`、`CHANGELOG.md`、`addons/character_studio/README.md`、`assets/art/stage/README.md`；
- 备份并登记到 `<工作区>\备份\` 与 `E:\elin_backup\`。

### WP9 · 我补充的基础质量项（原清单没写，但建议纳入）

1. **工具自检页/按钮**：一次检查 Node、Sculta(0.4.7)、Hullyeah(0.4.0)、BoneDry(0.2.0) 是否存在、版本、sha256 是否与记录一致、许可文本是否在；缺失时给出明确指引（例如 Node 路径）。含一键"复制诊断信息"。
2. **旧外部槽测试卫生**：旧逻辑测试依赖外部槽为空是历史包袱；用可覆盖路径根或 fixture 隔离，避免每次人工移目录的坑。
3. **临时文件与缓存清理**：`build/stage_studio/sculta/tmp`、旧烘焙残留、`build/sculta_test/` 等统一由 `core/paths.gd` 管理，测试结束自动清理；交付目录保持干净。
4. **性能基线**：记录 v2.1 基线（阿禾 82 文件 2.5s、顾婶 2.4s；Sculta 单模板毫秒级；Hullyeah 铺面 ~5.8s）；新功能不得让其劣化 >20%，队列运行时编辑器 UI 帧间隔不出现长卡顿；实测数字写入验收报告。
5. **文档一页速查**：`docs/21` 开头加「四页签 → 输入 → 按钮 → 产物位置 → 坑」速查表；每个按钮的失败提示与处理方式列清楚。
6. **第三方代码归属清单**：见 WP7 许可合规，避免以后忘了哪段是搬来的。
7. **明确不在本版范围**（防止范围蔓延）：
   - 不买 PixelLathe / AssetPlacer / Blender 付费插件；
   - 不接 Jolteon（无预编译 Windows 包、本机无 Rust）；
   - 不改主游戏，不把新模型强行替换游戏内铺面（舞台模块库只影响插件工作台）；
   - 不接在线 AI 生图 API（提示词库仍只负责写/复制/导出）；
   - 不做角色高模雕刻或 Blender 依赖。

---

## 四、实施顺序与里程碑

| 里程碑 | 内容 | 完成标志 |
|---|---|---|
| M0 | 调研定稿 + 本任务书确认 + 开工前备份 | 本文件确认；备份目录与 README 登记完成 |
| M1 | WP1 路线 A spike：BoneDry 绑定阿禾/顾婶并导出带动画 GLB；烘焙器接入 AnimationPlayer | 阿禾/顾婶至少一段真骨骼行走序列帧；spike 报告（成功/失败与原因） |
| M2 | WP1 定稿（A 或 B）+ WP2 SpriteFrames `.tres` / 预览 `.tscn` / frames_meta.json | `.tres` 可加载播放；真骨骼 manifest 正确 |
| M3 | WP5 参数 + WP3 批量队列 + WP4 舞台模块库 + WP6 历史对比 | 队列能一次跑多角色/多模板；舞台能显示模块并导出；历史回退可用 |
| M4 | WP7 规范化/模块化（core/ + 契约 + 路径/版本单一源 + 许可清单 + 测试隔离） | 旧测试与主工程回归全绿；目录与契约落地 |
| M5 | WP8 打包 + 全量实窗截图 + 文档 + 备份登记 | `dist/character-studio-vX.zip` 生成；验收报告完成 |

> 如果 M1 的 BoneDry 自动蒙皮在 Q 版模型上效果不行，M1 立即切换到路线 B（自研骨架权重），不要把时间耗在调 BoneDry 的通用人形上；切换决定要写进验收记录。

---

## 五、验收标准（建议写死）

1. **真骨骼**：阿禾、顾婶各有 idle / walk / run 真骨骼序列帧；walk 可见四肢迈步（不是整体 bob/sway）；`manifest.json` 的 `motion_mode`、`source` 与画面一致，不把静态程序化写成骨骼。
2. **Godot 即用**：`<role>.tres` 加载成功，动画名齐全（4 向 × 所选动作），`AnimatedSprite2D` 预览场景可直接播放；图集、横条、单帧、静帧尺寸与旧规格一致。
3. **批量**：一次队列含 ≥2 角色 + ≥4 模板，逐项成功/失败可见，单失败不影响后续，队列总报告落盘； UI 不冻结。
4. **舞台模块库**：至少 4 件 Sculta GLB 可在舞台按预设显示/隐藏；导出 PNG 与 `.tscn` 含模块；关掉模块时画面回到现有程序化舞台，无报错。
5. **参数/风格**：默认参数下产物与 v2.1 规格一致；像素模式（若启用）输出带明确标注与 MIT 声明；8192 保护生效。
6. **规范化**：`core/` 存在且各模块不再散落硬编码路径/版本；`plugin.cfg` 为唯一版本源；`THIRD_PARTY_NOTICES.md` 完整；旧测试全部通过且无需人工移外部槽。
7. **回归**：`compile_check` 全绿；新旧实窗测试通过；`tools\build-and-test.cmd` 574/0/0；不碰主游戏源码；所有改动前有备份且已登记。

---

## 六、风险与回退

| 风险 | 影响 | 应对 |
|---|---|---|
| BoneDry 自动蒙皮对 Q 版比例（大头、短肢、宽袖）效果差 | 真骨骼线延期 | 先 1 天 spike；不过关立刻切自研骨架权重（利用 `rig_gen.py` 按部件生成的优势）；BoneDry 样张保留为实验功能 |
| 烘焙器接入 AnimationPlayer 时受 Godot 导入缓存 / clip 命名差异影响 | 帧不对或丢动作 | 直接读 GLB 的 JSON chunk 列出 animations 名称；在 Godot 中 `find_children("*", "AnimationPlayer")`；缺失时给出明确错误码并回退静态模式 |
| 外部工具许可 / 搬运代码合规 | 分发风险 | GPL 只进程调用；MIT 搬运保留声明；付费/闭源只借鉴产品设计，不取代码 |
| 规范化搬目录破坏旧测试或外部工具路径 | 回归红灯 | 分步迁移，保留旧路径薄封装；每步跑编译 + 捕获测试 + 主工程回归 |
| 范围过大（一次做 8 个 WP） | 交付拖延 | 严格按 P0 → P1 → P2；WP7 只在功能稳定后收口；不把"锦上添花"塞进 P0 |

---

## 七、需要用户拍板的 4 个问题

1. **真骨骼路线**：同意先用本机已有的 BoneDry 做自动绑定试验，效果不好再自研骨架权重吗？（不额外下载、MIT；1 天左右能验证）
2. **像素风模式**：需不需要顺手合入 Godot Pixel Renderer（MIT）的像素化 shader 做可选 `style="pixel"`？默认仍是厚涂 2.5D。
3. **舞台模块库交互**：先做「预设坐标 + 面板开关/参数」够不够，还是一定要 3D 里鼠标拖拽摆放？
4. **版本号**：这轮是叫 v2.2.0（功能整合）再做 v3.0.0（规范化收口），还是直接统一叫 v3.0.0 一次发？同时是否要把插件和资源包重新打成 zip？

---

## 八、参考链接（2026-12-20 查阅）

- PixelLathe（Zlatko69，$9.99）：https://zlatko69.itch.io/pixellathe （搜索摘要：http://www.shturl.cc/d03a1e34a3cefca4348e583d88c0650e）
- Godot Pixel Renderer（bukkbeek，MIT，825 星）：https://github.com/bukkbeek/GodotPixelRenderer ；README：https://raw.githubusercontent.com/bukkbeek/GodotPixelRenderer/main/README.md
- Sprite Sage（keystoneintelligence，GPLv3）：https://www.keystoneintelligence.ai/spritesage ；itch：http://www.shturl.cc/069b4591418d0c5f9d648407fdd4a43b
- Blender Sprite Sheet Generator（GPL-3.0）：https://extensions.blender.org/add-ons/sprite-sheet-generator/
- Blender Pixel Sprite Baker（$12）：http://www.shturl.cc/67e02ef8f4dfb65a207b142400e6d766
- Blender Sprite Baker（KODOGEEK，$6.99）：http://www.shturl.cc/e6578cab876b3174d435333c3432ebad
- Scene2Sprite（MIT）：https://github.com/LudiDorici/scene2sprite
- ProtonScatter（MIT，3,059 星）：https://github.com/HungryProton/scatter
- Aseprite Wizard（MIT，1,415 星）：https://github.com/viniciusgerevini/godot-aseprite-wizard
- BoneDry 0.2.0（MIT，本地已有）：https://github.com/wrong-nebula/bonedry ；README：https://raw.githubusercontent.com/wrong-nebula/bonedry/main/README.md
- Sculta（GPL-3.0，本地已有 npm 0.4.7）：https://github.com/wrong-nebula/sculta
- Hullyeah（MIT/Apache-2.0，本地已有 0.4.0）：https://github.com/wrong-nebula/hullyeah
- Godot SpriteFrames / AnimatedSprite2D 文档：https://docs.godotengine.org/en/latest/classes/class_animatedsprite2d.html