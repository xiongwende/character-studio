# CharacterStudio · 国风 2.5D 工坊（v2.9.1）

Godot 4.8 编辑器插件：左侧竖导航 + 顶部栏 + 底部任务条的统一工作台，包含 **角色工坊 / 舞台工坊 / 资源包·提示词（ArtPack）/ 建模·烘焙（① 3D 建模 + ② 3D→2D 烘焙 + ③ 矢量设定（可选））/ 随机人物工坊（独立第五入口）** 五个工坊，另有 30 秒使用指南、可选的【AI 生成】通用接口与【工具自检】。
详细图文说明见仓库 `docs/21-国风2.5D工坊插件使用说明.md`；v2.5/v2.6 任务书与进度见仓库上级计划书（不随 zip 分发）。

## v2.9.1 修复与收口（2026-12-21，v2.9.0 的 bug 修复 + v3.0/v3.1 试点闭环）

- **P0 修复**：`CharacterShadow` 多页影子页每页各自保存纹理，按当前帧所属页取图，60fps/高倍率多页影子不再只剩最后一页；`PortraitComposer` 小图层默认不再被拉伸到整画布（仅 `fit_canvas=true` 才缩放），缺层回退 `fallback_image` 一并复制进导出包并检查 `preview.png` 保存结果（manifest 记 `preview_saved`）；随机人物工坊静态导出套用当前风格/表情/影子，开“导影”时真输出 `shadow/<方向>.png`，批量状态栏不再误报；三渲二透明贴图保留 alpha 且透明表面不画反壳描边。
- **P1 校验与闭环**：`RoleLibrary` 用 GLTFDocument 真实加载 GLB（网格/蒙皮/骨骼/动画/材质/贴图/透明/三角面/包围盒高度），支持 `height_m` 与 Mixamo/通用前缀骨名映射，禁止路径穿越与脚本字段，`invalid` 给出原因；Sculta 新增【刷新角色库】重建角色卡/下拉并列出未通过原因，完整检查器新增可选「组装清单」输入（空=自动发现外部角色目录 `assembly.json`）；`AssemblySpec.validate` 记录夹紧 warning、实跑 `fit_compatible` 并写 `fit_scale`；新增 `AssemblyMount` 真实挂载/染色/挂骨（缺件按 block 拦截整份清单并回退纯底模，写 manifest）；`SpriteBaker` 记录 `height_m/applied_height/material_missing/glb_info/assembly`。
- **P2 收口**：新增运行时示例 `CharacterRuntimeDemo`（加载导出目录、方向/动作、影子开关）、示例低模角色包 `characters/example_lowpoly/`（几何拼装 CC0，仅验证流程）、立绘画板 `PortraitPanel`、`AUTHOR_GUIDE.md`；README/CHANGELOG/THIRD_PARTY_NOTICES 与版本号同步 2.9.1。
- **实测**：`compile_check` 82/0；新增 `character_studio_v291_fix_test` 72/0；旧回归 `v29` 81/0、`v30_assembly` 34/0、`v31_portrait` 33/0、R1 六套 `26/63/42/26/46/43` 全 0 失败、R2 `formula 61/0、motion 43/0、export 76/0、head_render 9/0`；真窗 `r2_ui` 1280/1920 均 64/0、`r1_ui` 1280/1920 均 95/0；`v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 118/0、`v26_vector3d` 93/0、`v22_feature_test` 145/0；真窗实测示例低模烘焙（高度 1.8m、材质 8、国风平涂）与 `assembly.json` 自动挂载染色成功。日志在 `build/stage_studio/character_studio_v3/v291_logs/`。`artpack_dir_test`、`tool_update_test` 边界见 CHANGELOG。
- **如实边界**：v3.0/v3.1 仍为试点/预览，不是正式 3D 美术库或 Live2D 生成器；不含内置 3D 发/衣模型库与逐顶点几何穿模检测；示例低模仅验证流程；`material_missing` 在“有材质但无贴图”时也会置真以提示纯色风险。
## v2.9.0 新增（v2.9 底座 + v3.0 3D 起步 + v3.1 立绘分层试点，2026-12-21）

- **修用户反馈的三个点**：侧视短发/盘发后脑与后颈加底层发片（限制脸后安全带，不再露后脑肤色也不侵入脸颊）；腰带正面腰结+长垂带、背面镜像腰结+短垂带+后腰压线/中缝；PNG 保存偶发失败走 buffer 兜底。
- **随机人物工坊画面与导出升级**：CharacterSpec v2 扩展段/哈希/旧档迁移；影子模块（矢量椭圆、动作覆写、`shadow/<dir>.png` 独立导出、合成先影后人、运行时 `CharacterShadow`）；5 档帧率（8/12/24/30/60fps，非 6 帧关键姿态线性插值）；导出 1–6×、超采样 1–3、预检、超 8192 自动多页图集与跨页 SpriteFrames；四套 2D 风格与 7 表情（新增 `fx_sweat/fx_anger` 槽，主件 94/登记 173）；界面新增「画面」行（风格/表情/影子预览/导影/帧率预设）与导出扩展比例/超采样。**独立影子层导出在 UI 默认关闭（保旧 238 文件断言），需要时点【导影】或 API `shadow=true`**。
- **3D 生产线起步**：外部角色库 `characters/<id>/character.json + GLB` 契约与自动扫描、8 动作同名映射（idle/walk/run + 跛行/捂伤/负重/拄拐/抬手，烘焙面板默认只勾前三个）、三渲二预设（pbr/国风平涂/柔和纸感/清晰描边）、烘焙 manifest/credits 记录外部角色与许可；`bake3d/assembly_spec.gd` 提供 3D 底模+发衣鞋配饰组装清单、适配区间、冲突/依赖、参数级穿模预警、确定性随机组装、换色不重烘与挂载计划。真窗已实测外部 GLB + 国风平涂烘焙；**不含内置 3D 部件美术模型库与逐顶点几何检测**。
- **运行时组件**：`character_runtime/character_sprite.gd`（加载导出目录/多动作、播放/切向/速度/影子开关、缺动作回退）与 `character_shadow.gd`（影子页优先 + 实时回退）。
- **2D 立绘分层试点**：`portrait2d/` 提供 `portrait.json + layers/*.png` 协议校验、表情/眨眼/口型状态解析、PNG 合成、缺层跳过与 `fallback_image` 回退、眨眼/口型序列、分层包导出（preview/credits/manifest）；**试点不等于自动 Live2D/立绘生成**。
- **实测**：`compile_check` 79/0；`v29_test` 81/0；`v30_assembly_test` 34/0；`v31_portrait_test` 33/0；R1 六套 43/42/63/26/46/26 全 0 失败；R2 formula 61/0、motion 43/0、export 76/0、head_render 9/0；真窗 r2_ui 1280/1920 均 64/0、r1_ui 1280/1920 均 95/0；旧回归 `v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 118/0、`v26_vector3d` 93/0、`v22_feature_test` 145/0。日志与证据在 `build/stage_studio/character_studio_v3/`。`artpack_dir_test` 与 `tool_update_test` 本轮未复跑。

## v2.8.2 修复（随机人物工坊 R2.8.2：头部四向渲染全面修复）

- **根因**：`parts.json` 的 `style` 是短名（`low_bun/bald/douli/scholar_scarf/pin/ribbon` 等），`paperdoll/render/character_renderer.gd` 却拿完整部件 id 比较，导致 6 种发型全退化成同一发盖、4 种帽子全不画、所有发饰不画；现已统一改为短 style 名并修 `_slot_style` fallback。
- **去掉“辫子在头前面”**：删除 `_draw_hair_front_side` 中 `hair_long` 在脸后/耳前/胸前的额外发条（长发仍在身后）；书生巾正面不再垂两条长飘带，只在背面/侧面脑后显示，并删掉 `_draw_hair_back_up` 的重复飘带。
- **其余头部修复**：木簪 `col["wood"]` 空引用改 `ctx["wood"]`；`short_tied` 成人发饰对齐顶髻圆心、披发背面发饰落在发顶内侧；斗笠侧视改对称锥形轮廓；胡茬因 `VectorCanvas._span` 跳过不透明底上的半透明填充而不可见，改用调淡后的实色点，正/左/右均可见且背面不穿帮。
- **头部专项回归**：新增 `tests/paperdoll_r2_head_render_test.gd` **9 PASS / 0 FAIL**（6 发型×4 向最小差 57；披发侧视耳前/颈前发色占比 0.013/0.000、脑后 0.982/0.971；4 帽 76 次检查最小差 235；木簪/布带 40 次检查最小差 20；书生巾正面头区差 410/肩下 0、背/左/右 785/633/633；5 胡须×4 向最小差 11；7 动作×6 帧×4 向×4 头部配置 672 次渲染全非空）。证据在 `build/stage_studio/paperdoll_test/r2/head_audit/`（`01_hair_6x4.png` … `08_walk_left_long_hair_6frames.png`）。
- **版本与实测（2026-12-20）**：`plugin.cfg` 升 **2.8.2**，`workshop_root.gd` 子标题/技术详情、`core/paths.gd`、`v22_feature_test.gd` 版本断言同步；`compile_check` **68/0**；`paperdoll_r2_head_render_test` **9/0**；R2 `formula 61/0、motion 43/0、export 76/0、ui 1280/1920 均 64/0`（各 11 张真窗截图）；R1 六套 `43/42/63/26/46/26` 全 0 失败；R1 UI 兼容副本 1280/1920 均 **95/0**；旧回归 `v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 117/0、`v26_vector3d` 93/0；`v22_feature_test` **144 PASS / 1 FAIL**（既有队列主线程帧间隔 <1500ms 性能断言 1682ms，阈值未改、失败日志保留）。新日志在 `build/stage_studio/paperdoll_test/r2_headfix_logs/`；R2 输出刷新在 `r2/`，v2.8.1 旧证据归档 `r2_archive_v281/`，`r2_logs/` 与 `r1/` 正式证据未覆盖。
- **如实边界**：二维矢量平涂分件式渲染（非 3D 演算）；不含影子图；`VectorCanvas._span` 半透明叠加行为本轮未改（胡茬用实色点规避）；不改游戏源码与旧 NPC 素材。

## v2.8.1 修复（随机人物工坊 R2.8.1：动作骨架叠加对齐 + 拄拐接管手持物 + 导出界面/健壮性补齐 + 预览同步）

- **骨架叠加跟姿势**：`paperdoll/ui/paperdoll_preview.gd` 新增 `get_posed_skeleton_joints()`，与渲染器同序变换（root 位移/落地 → 头绕颈 → 上身绕髋 + 颠簸 → 腿脚补 root 偏移）；背面抬手不再左右镜像，左侧捂伤/前倾时头与脊柱跟随；静态/动作角标明确“静态四向（未选动作；R2 不含影子）”“锚点/包围盒为静态基准”。
- **拄拐不再叠画原道具**：`paperdoll/render/character_renderer.gd` 在自动手杖接管右手时跳过原 `hand_prop` 绘制；农人拿锄头选「拄拐/扶墙」只显示手杖，普通行走仍正常拿锄头。
- **导出界面补齐**：`paperdoll/ui/paperdoll_panel.gd` 新增第三行“动作导出”：比例下拉（1×–4×，默认 1×）、导出根目录输入框（默认 `CsPaths.PAPERDOLL_EXPORTS_DIR`，统一落入 `pd_<archetype>_<hash8>/animation/<action>/`）、【导出全部 7 个动作】按钮；非 `res://` 开头或含 `..` 的目录红字拒导；`export_current_action` / `export_all_actions` 透传 `scale` / `base_dir` 等选项；状态栏提示比例、单格尺寸与文件总数。
- **滑杆同步与导出器健壮性**：动作模式拖参数滑杆立即重算当前方向当前帧并保留姿态，不等 0.18 秒防抖；`motion/animation_exporter.gd` 失败时对本次新建目录整目录清理（覆盖旧目录只报错保留原文件），`character_spec.json` 写失败改为报错，`export_all_actions` 返回实际 `base_dir`。
- **版本与实测（2026-12-20）**：`plugin.cfg` 升 `2.8.1`，`workshop_root.gd` 文案/技术详情/子标题同步；`compile_check` **68/0**；R2 测试 `paperdoll_r2_formula_test` **61/0**、`paperdoll_r2_motion_test` **43/0**、`paperdoll_r2_export_test` **76/0**、`paperdoll_r2_ui_test` 1280×720 与 1920×1080 均 **64/0**（各 11 张真窗截图，新增骨架叠加 2 张）；R1 六套 `43/42/63/26/46/26` 全 0 失败；R1 UI 兼容副本 1280/1920 均 **95/0**；旧回归 `v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 117/0、`v26_vector3d` 93/0；`v22_feature_test` **144 PASS / 1 FAIL**（既有队列主线程帧间隔 <1500ms 性能断言 1521ms，阈值未改、失败日志保留）。新日志在 `build/stage_studio/paperdoll_test/r2_fix_logs/`，R2 输出刷新在 `r2/`，`r2_logs/` 旧日志与 `r1/` 正式证据未覆盖。

## v2.8.0 新增（随机人物工坊 R2：遮挡修复 + 形状化人体公式 + 骨架动作 + 四向行走/动作帧预览与导出）

- **修掉穿透与杂线**：重写渲染器变换栈与层次；衣服/裤子/衣料不再穿透到脸部正面，头饰/披发/络腮胡叠加也不盖住脸部中央；发际线平顺拱形（中心最高、向两侧单调下降）；圆脸妇人/清瘦少年/孩童不再出现胡须；无胡须人物下半脸、脸颊、眼周无头发色块；7 套动作 × 2 帧 × 正侧视复检无衣料入脸。
- **形状化人体（不是只放大比例）**：新增 `formula/face_shapes.gd` 六套脸型母版（圆/鹅蛋/方/长/心形/菱形，各 9 个半宽曲线控制点）与多母版权重混合；`face_formula.gd` 正面 15 点 Catmull-Rom 加密闭合轮廓、侧面轮廓、4 种眼型/眉鼻嘴角变化；`body_formula.gd` 平滑躯干、姿态链、骨架扩至 `core 20 / all 60 / secondary 27` 关节；`leg_formula.gd` 曲线大腿/小腿/侧视鞋底，换大腿/小腿部件真实改变轮廓；7 种手型（渲染 ≥5 种不同）；8 母版 × 4 向 32 张互不相同。
- **7 套动作模板与四向动画**：新增 `motion/pose_library.gd`：自然站立 `stand`、普通行走 `walk`、受伤跛行 `injured_walk`、捂伤站立 `injured_hold`、背负重物 `carry`、拄拐/扶墙 `cane`、抬手/持物 `raise`，每套 6 帧 × 4 向（共 168 个姿态帧），含根位移/颠簸/躯干与头旋转/双臂肩肘耸肩/双腿髋膝抬脚外展踝/手型/拐杖道具，全部确定性计算。
- **预览与逐帧**：中栏方向按钮后新增【动作】下拉（静态四向 + 7 套动作）、【▶ 播放/⏸ 暂停】、【‹】【›】逐帧、帧号标签 `n/6 · 8fps`（静态显示「静态」）；暂停时可点中央大图切下一帧；切方向按需补齐该方向 6 帧并保持播放；静态下点播放自动切到普通行走；动作模式下换母版/改参数/换件重算动作帧；静态四向默认视图与 R1 行为不变。
- **导出动作帧**：顶栏新增【导出动作帧】（静态未选动作默认导 `walk`）；新增 `motion/animation_exporter.gd`，输出到 `build/stage_studio/exports/paperdoll/pd_<archetype>_<hash8>/animation/<action>/`：24 张单帧 PNG（4 向 × 6 帧，192×288 透明底，`scale 1–4` 可选 384×576）、四向横条精灵表 `sheets/<dir>.png`、总表 `sheets/all_directions.png`、宣纸底预览 `preview.png`、SpriteFrames `<action>.tres`（4 动画各 6 帧、speed=8、loop=true、AtlasTexture region 自动指向横条）、可实例化预览场景 `<action>_preview.tscn`（`PaperdollActionPreview` + `AnimatedSprite2D`）、`character_spec.json`、`frames_meta.json`（v2：帧时长 0.125s、单格/锚点/scale/超采样/状态指纹/各向 region）；`export_all_actions` 可一次导出 7 动作。
- **R1 旧档只读兼容 + 一键迁移**：`CharacterSpec.FORMULA_GEN=2`；`formula_gen` 写进导出/新档但不进 `state_hash`（`RULESET_VERSION` 仍 `pd-r1-1.0.0`、R1 指纹不变）；载入无 `formula_gen` 的 R1 旧档只读兼容、67 参数/77 槽位不变、按 R2 公式重绘并提示；左栏【迁移当前 R1 旧档为 R2】只补 `formula_gen=2`，点【保存当前】落盘。
- **版本与实测（2026-12-20）**：`plugin.cfg` 升 `2.8.0`；`compile_check` **68/0**；R2 测试 `paperdoll_r2_formula_test` **61/0**、`paperdoll_r2_motion_test` **41/0**、`paperdoll_r2_export_test` **75/0**、`paperdoll_r2_ui_test` 1280×720 与 1920×1080 均 **53/0**（各 9 张真窗截图）；R1 六套复跑 **43/42/63/26/46/26 全 0 失败**；R1 UI 兼容副本 1280/1920 均 **95/0**；旧回归 `v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 117/0、`v26_vector3d` 93/0；`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败仍为既有队列主线程帧间隔性能断言，阈值未改、失败日志保留）。证据与日志：`build/stage_studio/paperdoll_test/r2/`、`r2_logs/`，R1 正式证据 `r1/` 未覆盖。
- **如实边界**：R2 仍为二维矢量平涂分件式动画（7 动作 × 4 向 × 6 帧 @8fps），不是 3D 模型演算；**不含**影子图（留 R3）、批量抽屉、完整角色包、动作曲线编辑器/自定义动作录入；不改游戏源码与旧 NPC 素材。

## v2.7.0 新增（随机人物工坊 R1：参数化 2D 人物底模 + 部件库 + 默认区间 + 静态四向导出）

- **独立第五入口**：左侧导航新增「随机人物工坊」，不并入前四个工坊；旧 `_pages/_tab_buttons/_nav_buttons` 仍为 4 项、旧子页索引与文案兼容，完整检查器在第五页自动展开全部参数分组与档案 JSON。
- **参数化矢量底模**：`paperdoll/spec/` 定义 67 个参数（默认值/默认区间/硬区间/步长），12 个常用滑杆（身高、头身、脸长、肩宽、腰宽、臀宽、肚子、腿长、臂粗、腿粗、眼睛大小、嘴巴宽窄）；`paperdoll/formula/` 用 F1–F15 公式按参数算骨架、脸型、腿部、衣服与配色，再经 `paperdoll/render/` 的二维矢量画布渲染四向平涂人物（1× 单格 192×288，脚底锚点 (96,270)，透明底）。
- **默认区间防怪胎（默认开启，不锁死）**：每个参数都有默认区间与更宽的硬区间，另有 C1–C12 交叉规则（如下颌宽/颧骨宽、头高与画布安全框、躯干/腿长比例等）；随机只抽样默认区间；单参可【解除】到硬区间，解除后仍标“超出默认区间”但不算无效；可【恢复】或恢复全部默认；硬区间不可越过。8 母版 × 67 参数逐项拉到默认区间端点 1072 例全部严格通过、拉到硬区间端点 1072 例全部硬通过；极端组合仍被硬规则拦住。
- **部件槽与首期素材库**：8 个母版（清瘦少年/圆脸妇人/方脸壮汉/瘦削老者/富态掌柜/机灵孩童/高挑书生/结实农夫）、8 组平涂色板；92 件主件 + 发片 18 + 衣片 40 + 自动占位 21，共登记 171 件；77 个验收槽、34 个可编辑槽，**腿部独立拆成 5 段（大腿/膝/小腿/踝/脚）×左右 = 10 槽**；帽子挡高发髻、短披风×背挂、儿童禁胡须、光头×发饰、手持道具身份限制等冲突会在界面置灰并说明原因，强行选中会被拒绝。
- **界面与导出**：左列 8 母版卡 + 已保存人物，中间大图 + 四向缩略图 + 叠加显示（安全框/骨架点/脚底锚点/包围盒/深底/宣纸底），右列默认区间总开关 + 常用 12 参数 + 34 槽（腿部 10 槽默认展开）+ 完整检查器；支持种子/按种子/随机一个人/换一批/保存/载入/坏档拒收；【导出静态预览】输出四向 384×576 透明 PNG（down/up/left/right.png）+ 2×2 宣纸底 `preview.png`（768×1152）+ `character_spec.json` + `preview_notes.txt` 到 `build/stage_studio/exports/paperdoll/<角色_指纹>/`；存档在 `build/stage_studio/paperdoll/saved/index.json`。
- **版本与实测（2026-12-20）**：`plugin.cfg` 升 `2.7.0`；`compile_check` **65/0**；新增 7 个 R1 测试 `paperdoll_schema_test` 43/0、`paperdoll_guard_test` **42/0**、`paperdoll_formula_test` 63/0、`paperdoll_leg_test` 26/0、`paperdoll_part_rules_test` 46/0、`paperdoll_determinism_test` 26/0（50 种子哈希全不同、重复渲染逐字节一致）、`paperdoll_r1_ui_test` 1280×720 与 1920×1080 均 **95/0**（各 7 张实窗截图）；旧回归 `v25_t1_t3` 50/0、`v25_t4` 39/0、`v25_t5` 81/0、`character_summary` 117/0、`v26_vector3d` 93/0；全部正式日志在 `build/stage_studio/paperdoll_test/r1/logs/`。
- **如实边界**：R1 只做静态四向与参数底模，**不含**行走/待机动画帧、2D 纸娃娃骨架出帧、影子图、批量抽屉、完整角色包导出；不改游戏源码与旧 NPC 素材；导出的是单张静态预览与 JSON，不是可直接进游戏的 SpriteFrames。

## 装进任意 Godot 4.8 工程

1. 把本目录（`character_studio/`）整个拷进目标工程的 `addons/`；
2. 项目设置 → 插件 → 勾选 **CharacterStudio · 国风 2.5D 工坊**（Forward+ 后端推荐）；
3. 编辑器顶部主屏出现 **【国风 2.5D 工坊】**，或菜单 **项目 → 工具 → 国风 2.5D 工坊**；
4. 不依赖 C#/.NET；清空所有资源槽仍可生成主街舞台。外部工具（Node / Sculta / Hullyeah / BoneDry）不随 zip 分发，按 `THIRD_PARTY_NOTICES.md` 的路径放置后可在【工具自检】核对版本与 sha256。

## v2.6.1 新增（四维审查修复：矢量设定改为可选 + 模块化/数据安全/闭环增强）

- **矢量设定不强制**：`建模·烘焙` 子页顺序改为 **① 3D 建模（默认）→ ② 3D→2D 烘焙 → ③ 矢量设定（可选）**；旧 `show_subtab(0)=建模 / (1)=烘焙 / (2)=矢量` 索引兼容。矢量页标题、提示、空状态、主壳指南与技术详情都写明“可选，不做也能直接用 ①②”。
- **资产改名与删除**：矢量资产卡新增名称输入框 +【改名】+【删除】；改名只改显示名、不改目录；删除先弹确认框，确认后才删文件，删当前资产会自动切到其它资产。
- **坏稿不覆盖旧资产**：`vector_store.import_svg` 改为先检查、通过才写入；坏 SVG 被拒收时保留原画稿/导出图/模型，界面红字说明“原画稿/导出图保持原样，未被覆盖”。
- **GLB 真解析**：`vector_store.register_model` 用 `GLTFDocument` 真正解析 GLB，假文件头/损坏文件拒收且不覆盖旧模型。
- **AI 窗口→矢量资产闭环**：矢量页 3D 模型卡片新增【在 AI 窗口生成 3D…（可选）】真实入口，带入 `vector3d` 上下文；AI 窗口完成图生 3D 后通过 `set_model_backfill_handler()` 自动登记到对应资产、追加来源链并刷新 3D 预览；本地模拟器下自动填 `mock-3d-v1`，运行中防重复点击。AI 面板任务类型菜单改由 `ai_bridge.gd` 的 `ALLOWED_TYPES/TASK_TYPE_LABELS` 单一来源生成；`programmatic_get_summary()` 增加 `last_vector_backfill`。
- **版本单一来源**：`bake3d/sprite_baker.gd` 的 `SPRINT_VERSION` 改为运行时读取 `plugin.cfg`；`plugin.cfg` 升 `2.6.1`；`v22_feature_test.gd` 版本断言同步 2.6.1。
- **实测（2026-12-20）**：`v26_vector3d_test` 扩至 **93 项**，1280×720 与 1920×1080 均 **93 PASS / 0 FAIL**（EXIT=0，各 14 张实窗截图 + 报告，输出 `build/stage_studio/v261_test_1280|1920/`）；`compile_check` **49/49**；`v25_t1_t3` 1280/1920 均 50/0；`v25_t4` 1280/1920 均 39/0；`v25_t5` 1280/1920 均 81/0；`character_summary` 1280/1920 均 117/0；`artpack_dir` 66/0；`tool_update` **96/2**（仅 Hullyeah/BoneDry 联网最新版检查失败，当前无外网）；`v22_feature_test` **144 PASS / 1 FAIL**（既有队列帧间隔 <1500ms 性能断言，实测 1886ms；v2.6.0 同机 2038ms 同项失败，阈值未改、失败日志保留）。
- **如实边界**：矢量设定是可选辅助步骤；真实图生 3D 厂商适配器未接，AI 窗口图生 3D 仍是本地模拟占位方块（界面/来源链明确标注模拟）；OpenAI 兼容图片适配器仍只支持文生图/润色；外部 GLB 不自动注入现有自动烘焙角色列表。

## v2.6.0 新增（矢量设定：三视图 SVG → 3D 输入图 → GLB 模型）

> 注：v2.6.0 最初将矢量设定排在子页第一；v2.6.1 已按用户要求改为“可选第三步”，以下为 v2.6.0 历史记录。

- **位置与流程**：「建模·烘焙」从两个子页改为三个子页：**① 矢量设定（新）→ ② 3D 建模 → ③ 3D→2D 烘焙**；旧索引 `show_subtab(0)=建模`、`show_subtab(1)=烘焙` 保持兼容，新页为 `show_subtab(2)`。矢量设定的定位是给人物/物件用的 3D 前置“施工图”，不是最终美术成品。
- **标准四格 SVG 模板** `vector3d/vector_template.gd`：固定 1600×800 画布、四格各 400×800（左→右：正面/侧面/背面/顶面），地面线 y=720；人物必画正/侧/背（顶面可选），物件必画正/侧/顶（背面可选）；`guide` 层只放辅助线/说明，导出 3D 输入图时自动剥离。
- **SVG 导入检查** `vector3d/vector_check.gd`：画布必须 1600×800、必画 `view_*` 分组存在且有图形、禁止 `<image>`/data:image 位图、禁止未转曲 `<text>` 等；渐变/滤镜与可选视角为空只提醒不阻断；错误提示写“为什么 + 下一步”。
- **3D 输入图导出** `vector3d/view_exporter.gd`：一键按视角裁出 PNG（默认 2×，每张 800×1600，统一白底、自动去 guide），另存 1× `clean_sheet.png`；清单写入资产 `manifest.json`。
- **资产存储** `vector3d/vector_store.gd`：每个资产独立目录 `build/stage_studio/vector3d/<asset_id>/{source,views,model}/` + `manifest.json`（schema 1：类型/目标/来源/模板版本/SVG 检查结果/导出/模型/来源链）；已有画稿时重生成模板只另存 `blank_template.svg`，不覆盖 `sheet.svg`；导入 SVG 后清空旧导出，换稿不混用旧输入图。
- **3D 模型预览与导入** `vector3d/vector_model_view.gd`：`GLTFDocument` 运行时读取 GLB（不依赖导入缓存），自动居中缩放、转台预览；`register_model` 只收 `.glb` 并校验 `glTF` 魔数，拒收时给出原因与下一步；模型来源记入 manifest 与来源链（手动导入 / 本地模拟 / 未来 AI 服务商）。
- **AI 图生 3D（调用层 + 本地模拟器）**：`ai/ai_bridge.gd` 新增任务类型 `image_to_3d`（至少 1 张视图参考图、提示词可空、默认输出 `.glb`）；`ai/ai_provider_mock.gd` 新增 `image_to_3d` 与 `mock-3d-v1`：产出 24 顶点 / 12 三角面的占位方块 GLB，结果与界面明确标注 `simulated=true` /“本地模拟占位方块，不冒充真实模型”；`ai/ai_panel.gd` 支持“图生 3D”任务类型、参考图列表与矢量设定上下文带入、3D 结果展示。OpenAI 兼容图片适配器仍只支持文生图/提示词润色，真实图生 3D 厂商未接入。
- **界面** `vector3d/vector_panel.gd`：左侧四步卡片（资产 → ① SVG → ② 输入图 → ③ GLB 模型 → ④ 回检与下一步），右侧预览页签（设定稿/正面/侧面/背面/顶面/3D 模型），底部状态与来源链；每步一句用途 + 唯一主按钮（【检查并导出 3D 输入图】），错误红字给原因；继承旧模型→烘焙页面入口（带回模型路径与边界说明）。
- **版本与纳管**：`plugin.cfg` 升 `2.6.0`；`SPRINT_VERSION`、`v22_feature_test.gd` 版本与 generator 断言同步 2.6.0；`compile_check.gd` 纳入 6 个矢量脚本，共 **49 项**。
- **实测（2026-12-20）**：新增 `tests/v26_vector3d_test.gd`，1280×720 与 1920×1080 均 **68 PASS / 0 FAIL**（EXIT=0，各 13 张实窗截图 + 报告，输出 `build/stage_studio/v260_test_1280|1920/`）；`compile_check` **49/49**；`v25_t1_t3_test` 1280/1920 均 50/0；`v25_t4_test` 1280/1920 均 39/0；`v25_t5_test` 1280/1920 均 81/0；`character_summary_test` 1280/1920 均 117/0；`artpack_dir_test` 66/0；`tool_update_test` 98/0；`v22_feature_test` 144 PASS / 1 FAIL（唯一失败仍为既有“队列运行期间主线程最大帧间隔 <1500ms”性能断言，本轮实测 2038ms，阈值未放宽、失败日志保留）。
- **如实边界**：第一版不做插件内自由矢量画板（外部矢量软件作画后导入 SVG），不做 AI 厚涂图自动转矢量；真实图生 3D 厂商适配器未接，当前只能手动导入外部 GLB 或用本地模拟器跑通登记/预览/来源链；对外部 GLB 尚不自动注入现有“阿禾/顾婶”自动烘焙角色列表（带回烘焙页会显示模型路径与说明，现有自动烘焙仍用内置角色与绑定源）；插件内设定稿预览不渲染 SVG 里的 `<text>` 文字（Godot 矢量渲染限制），四格顺序用标题栏说明，用矢量软件打开模板文件可看到完整说明文字。

## v2.5.0 新增（统一壳层 + 提示词四视图工作台 + 可选 AI 通用接口 + 步态修复 + 路径清理）

- **统一壳层（T1–T3）**：`ui/cs_ui_kit.gd` 公共组件；`workshop_root.gd` 左侧导航（四工坊 + 一句副标题）、顶部栏（页标题 / AI 生成 / 完整检查器 / 使用指南 / 工具自检）、底部任务条（人话状态 / 任务状态 / 技术详情）与 30 秒指南遮罩。舞台工坊默认“三张气氛卡 → 大预览 → 一键导出”，灯光/镜头/模块库进完整检查器；建模·烘焙默认 4 张 Sculta 模板卡、默认成品预览、3D→2D 角色卡 + 清晰度/画风/偏好 + 一键生成 + 预览台播放，旧绑定/高级参数/队列/历史/脚本/四视图/碰撞壳全保留在完整检查器；角色工坊三栏与旧 64×96 模板不动。
- **3D→2D 行走图步态修复**：根因是 BoneDry 标准 biped 朝 +X 而中模朝 +Z，原绑定左右腿骨落在前后，导致身体像蛇一样前后扭动。`rig3d/role_rig_bridge.gd` 增加 `SOURCE_ALIGN_DEG=90` / `RIG_AXIS_FIX="y90_v1"`（导出绑定源 GLB 前绕 Y +90° + `refine_skin(gate=true)` + manifest 记朝向标记 + `ensure_current_rig()`）；`bake3d/sprite_baker.gd` 挂载绑定产物时第一层子节点绕 Y -90°。重绑重烘阿禾/顾婶后，侧视清晰看到双脚前后迈开、手臂摆动、脸部稳定。
- **路径规范化与清理**：导出统一到 `build/stage_studio/exports/{stage,sculta,artpack,prompts}`，导入源统一到 `build/stage_studio/import/rig_source`；外部工具归位 `tools/ecosystem/{bonedry,hullyeah}/current/`；删过期测试目录/临时日志/旧工具目录/根 zip；`dist/` 只保留 `archive/`（旧版 zip）、`releases/`（当前发布包）、`packs/`（资源包）。打包临时目录改到 `build/stage_studio/dist_stage/` 并在打包后清理，过滤 `tests/`、`*.import`、`*.log` 等。
- **T4 提示词工作台**：`artpack/prompt_workbench.gd` 管理变量记忆 / 最近使用 / 拼装方案 / 结果记录；提示词页四视图「使用 / 编辑 / 拼装 / 结果回填」：全文搜索（中英文正负词/槽位/目录/变量名）、一键复制完整中英文提示词、多块拼装与保存方案、登记结果图并对照参考图、结果可写入资源槽并保留“配方卡 → 结果图 → 资源槽”来源链；内置卡补齐三视图/行走图规范/江南水乡场景/灯笼摊，共 13 张。
- **T5 AI 通用接口（可选）**：
  - **B1 调用层** `ai/ai_bridge.gd`：统一任务类型（文生图 / 图生图 / 提示词润色）与请求结构；统一进度、取消、自动重试（0–3 次）、错误归一（含 HTTP 状态与“下一步”指引）、任务历史；适配器可插拔。
  - **适配器**：`ai_provider_mock.gd` 本地模拟器（不联网，约 1 秒产出带“模拟条纹”的示意图并明确标注“AI 模拟”）；`ai_provider_openai_image.gd` OpenAI 兼容接口（`/images/generations` 文生图、`/chat/completions` 提示词润色，Base URL / 模型 / 密钥可配）。
  - **B2 回填层** `ai/ai_backfill.gd`：结果记录含任务号/服务商/模型/模拟标记/变量快照/来源链；可自动或手动登记到当前提示词卡结果图册，确认后一键写入目标资源槽（AI 来源链在写槽后仍保留）。
  - **窗口与入口** `ai/ai_panel.gd`：左侧“① 服务商与密钥”，右侧“② 生成内容 / ③ 结果与回填 / 最近任务”；入口在顶栏【AI 生成】、提示词卡使用视图【用 AI 生成…】、资源槽页【用 AI 生成当前槽位图…】；密钥只存 `user://character_studio_ai.json`，界面与日志打码，不入库、不进发布包。不接 AI 也能完整使用全部基础工坊。
- **版本与打包**：`plugin.cfg` 升 `2.5.0`，`bake3d/sprite_baker.gd` `SPRINT_VERSION` 同步，`v22_feature_test.gd` 版本/generator 断言同步 2.5.0，`compile_check.gd` 增至 43 项；发布包输出 `dist/releases/character-studio-v2.5.0.zip`。
- **实测（2026-12-20）**：`compile_check` **43/43**；`v25_t1_t3_test` 1280/1920 均 **50 PASS / 0 FAIL**；`v25_t4_test` 1280/1920 均 **39 PASS / 0 FAIL**；`v25_t5_test` 1280/1920 均 **81 PASS / 0 FAIL**（不真实联网）；`character_summary_test` 1280/1920 均 **117 PASS / 0 FAIL**；`artpack_dir_test` **66 PASS / 0 FAIL**；`tool_update_test` **98 PASS / 0 FAIL**；`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败为既有“队列运行期间主线程最大帧间隔 <1500ms”性能断言，本轮 1770/2597ms，阈值未放宽、失败日志保留）；重绑重烘阿禾/顾婶后 `index.json` 为 `baked_ok=2 / baked_issue=0 / legacy_ok=1`。
- **如实边界**：AI 第一版只内置本地模拟器 + OpenAI 兼容（文生图/提示词润色），图生图当前仅模拟器支持；真实联网需用户自备 Base URL 与 API Key，本轮未消耗真实额度，适配器请求体/响应/错误用纯函数与缺配置失败路径验证；尚无图生 3D 适配器；模拟结果带底边斜纹并明确标注“AI 模拟”，不冒充真实作品；行走图为 4 向 6 帧、脚部刚性分段迈步，不是写实级蒙皮。

## v2.4.0 新增（角色成品汇总 + 角色工坊动态画布 + 建模·烘焙折叠与新尺寸）

- **保留与取舍**：保留角色工坊原有三栏 UI 设计（左目录/动作、中预览、右信息），保留 64×96 旧版 2D 模板、四向播放/单步/变速/锚点脚圈/模板校验/复制 rig-gen 命令；建模·烘焙的全部功能、控件、日志、队列、历史也一个不删，只把不常用的高级参数与批量历史收进折叠区，并补齐更大单格尺寸。
- **角色成品汇总目录**：角色工坊左栏新增两段树——`▣ 成品汇总（N）`（3D 烘焙成品，如 `阿禾 · 3D烘焙 · 192×288`、`顾婶 · 3D烘焙 · 192×288`）与 `▣ 旧版 2D 模板（N）`（`阿禾 · 64×96`，旧动作/脚圈/校验保活）；默认优先选成品汇总里的第一个角色。
- **动态画布预览**：中栏预览不再写死 64×96；选中成品时按该角色实际单格尺寸（如 192×288）动态布局，保留播放/单步/变速/锚点脚圈，并新增【适应窗口】【100%】【−】【＋】与缩放百分比读数；按 `frames_meta.json` 的 region 行号取动作行，不会把 walk/run 行错位；旧版 64×96 仍以 4×（256×384）显示。
- **右栏规格与校验**：成品模式显示来源路线（`rigged_glb / rigged_skeletal_clips` 等）、单格尺寸/锚点、动作/方向/帧数、manifest/frames_meta/SpriteFrames/预览场景是否齐全、最近烘焙时间与校验结果（问题/提示分开列出，不静默）；【去建模·烘焙继续制作 →】一键跳到建模·烘焙并选中该角色；【刷新汇总并重新校验】强制重扫。旧模板模式继续显示原模板/动作/四向帧数校验报告与【复制 rig-gen 命令】。
- **汇总索引 `core/character_summary.gd`**：扫描 `build/stage_studio/sprite_bake/<role>/` 与 `assets/art/character_studio_bake/<role>/` 的 manifest / frames_meta / 图集 / SpriteFrames / 预览场景，外加 `roles/` + `templates/` 的旧版 2D 角色，生成 schema 1 的 `assets/art/character_studio_bake/index.json`；不搬文件、不改产物。每次烘焙成功、真骨骼绑定成功、烘焙回退、队列成功结束由 `sculta_panel.gd` 自动 `rebuild()`；主壳收到 `assets_changed` 或切回角色工坊页时重新读取索引刷新目录树；`load_or_build` 在索引缺失或损坏时自动重扫重写。只有 manifest 缺 frames_meta 时按 `atlas_layout` 或 ACTIONS 规范行序兜底；缺部分图集/缺 SpriteFrames/缺预览场景/缺旧模板均如实写入 validation。
- **建模·烘焙折叠**：常用区保留角色/真骨骼绑定、单格/方向/风格、图集预估、真骨骼开关、Auto-fit、主操作按钮与结果栏；`▸ 高级参数（边距 / 超采样 / 相机与灯光 / 逐动作帧数 / 规格说明）` 默认收起，展开为原有全部高级控件；`▸ 批量队列 / 运行说明 / 烘焙历史` 默认收起，展开为原队列按钮、运行说明与烘焙历史。
- **更多/自定义单格尺寸**：预设新增 `超大 384×576`（`xl`）与 `特大 512×768`（`xxl`），另加 `自定义…`（宽 64–512、高 64–768，返回 `Vector2i`，`cell_preset="custom"`）；单格下方实时显示每向图集预估尺寸/方向张数与 8192px 上限，超限时红字提示，`run_bake()` 在进入渲染前直接拒绝并写清原因（不产生半套产物）。
- **版本**：`plugin.cfg` 升 `2.4.0`（唯一版本源），`bake3d/sprite_baker.gd` `SPRINT_VERSION` 同步；`tests/v22_feature_test.gd` 版本与 generator 断言同步到 2.4.0；`compile_check.gd` 加入 `core/character_summary.gd`（35 项）。
- **测试**：新增 `tests/character_summary_test.gd/.tscn`，1280×720 与 1920×1080 均 **117 PASS / 0 FAIL**（EXIT=0，每版 5 张实窗截图：成品汇总/旧版模板/烘焙常用折叠/高级参数展开/批量历史展开）；覆盖索引字段与动作行号、manifest-only/缺图集/缺 tres/缺模板/坏索引夹具、动态画布适配与 100%/缩放、64×96 4× 保留、跳转定位、折叠区全部旧控件、6 种单格选项/自定义/图集预估/超限拒绝、Baker 配置解析；`compile_check` **35/35**。
- **回归**：`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败仍是既有队列主线程最大帧间隔 <1500ms 断言，本轮 1579ms，未改阈值）；`tool_update_test` 1280×720 **98 PASS / 0 FAIL**；`artpack_dir_test` **66 PASS / 0 FAIL**；主工程 `build-and-test.cmd` **574 通过 / 0 失败 / 0 跳过**（首轮 573/574 因 `project.godot` 缺两行显示键，补回后复跑通过，失败日志保留）。
- **如实边界**：`384×576 / 512×768 / 自定义` 本轮完成了 Baker `resolve_config` 解析与 clamp、面板选项/图集预估/超限拒绝的自动验证，未在真实角色上整轮重烘高分辨率大图；渲染与导出走与 192×288 相同的既有路径。成品汇总不自动搬运/复制产物，只做索引；旧 `build`/`assets` 输出位置不变。

## v2.3.0 新增（外部工具自动更新 + 统一适配器起步）

- **清单 schema 2（单一来源）**：`tools_manifest.json` 升 schema 2，保留旧字段 `required_version` / `sha256` / `license` / `source` 兼容 `CsToolLocator`；新增全局 `update`（默认模式 `notify`、`channel=stable`、`staging_root=res://tools/_staging`、`backup_root=res://tools/_backups`、`state_path=user://character_studio_tool_updates.json`）与每个工具的更新源 / 落位目录 / 命令契约。
  - `node`：`notify_only`（只提示，不自动安装）。
  - `sculta`：npm 包 `sculta-3d`，元数据 `https://registry.npmjs.org/sculta-3d/latest`，tgz 包，校验 `dist.shasum`（SHA-1）；落位 `tools/sculta/npm/node_modules/sculta-3d/`。
  - `hullyeah`：GitHub Release `wrong-nebula/hullyeah` 最新稳定版，资产规则 `^hullyeah-v.*-windows-x86_64\.zip$`，校验 GitHub `digest`（sha256）；落位 `tools/ecosystem/hullyeah/current/`，旧目录 `hullyeah-v0.4.0-windows-x86_64/` 保留兼容。
  - `bonedry`：GitHub Release `wrong-nebula/bonedry` 最新稳定版，资产规则 `^bonedry-windows-x86_64\.zip$`，校验 GitHub `digest`（sha256）；落位 `tools/ecosystem/bonedry/current/`，旧目录 `target/x86_64-pc-windows-msvc/release/` 保留兼容。
- **P0 纯解析层 `core/tool_manifest.gd`**：`CsToolManifest` 校验 schema 2，拒绝 draft / prerelease / 带 `-` 的预发布版本；按正则选 GitHub 资产并解析 `digest`、`size`；npm 解析 `version` / `tarball` / `shasum` / `integrity`；上游缺摘要时保留空摘要（后续拒绝自动安装）。
- **P1 更新核心 `core/tool_update_manager.gd`**：`CsToolUpdateManager` 不依赖 UI，流程为「检查更新（调用方喂上游 JSON）→ 用户确认 → 下载到 staging → 摘要校验 → 解包 → 对 staging 二进制做冒烟测试 → 备份当前版本 → 原子替换 → 替换后校验」，任一步失败不改动当前工具：
  - **更新模式**：`locked`（锁定不升级）/ `notify`（默认，提示后点按钮升级）/ `auto`（打开弹窗检查时自动逐个升级；不是后台常驻静默替换）。
  - **安全边界**：只接受 https 且命中 `allowed_hosts` 的下载地址；缺 sha256/shasum 摘要拒绝自动安装；zip 用 `ZIPReader`、tgz 用系统 `tar`；拒绝绝对路径 / 盘符 / `..` 路径穿越；单归档 ≤64MB、解压总量 ≤256MB、文件数 ≤5000。
  - **真实工具冒烟**：Sculta `box(0.2,0.2,0.2)` 导出并校验 GLB；Hullyeah 对随包 `sample_lantern.glb` 做 `weld()` 导出并检查 JSON `ok:true`；BoneDry 用 `biped_rig("hero", res=12)` 导出 GLB。
  - **备份与回滚**：替换前把旧版整目录复制到 `tools/_backups/<tool>/<版本>_<时间戳>/` 并写 `_cs_backup.json`；`rollback_last(tool_id)` 先对备份副本做冒烟再替换，成功后清除回滚标记；替换后版本不符会**自动回滚**。更新历史/最近检查/最近备份写入 `user://character_studio_tool_updates.json`（最多 50 条）。
- **P1 网络与界面**：`core/tool_update_net.gd`（HTTPRequest 协程封装 JSON 获取与文件下载）；`core/tool_update_dialog.gd`（工具自检弹窗升级：更新模式下拉、【检查更新】【升级所选】【回滚上一版】【复制诊断信息】、5 列工具表与详情区）。主壳 `workshop_root.gd` 原【工具自检】按钮改开该弹窗；旧 `CsToolLocator.diagnosis_text()` / `get_tool_diag_text()` 文本保持兼容。弹窗固定尺寸并关闭 `wrap_controls`，避免 Godot 自动换行 Label 最小尺寸与 Window 自适应循环把窗口撑高。
- **路径与调用链适配**：`CsToolLocator`、`ScultaBridge.hullyeah_path()/bonedry_path()`、`RoleRigBridge.bonedry_exe_abs()` 统一**优先 `current/`，缺失时回退旧 legacy 路径**；`CsToolLocator` 对已升级到高于旧基线版本的工具按版本匹配（sha 不再对比旧基线），保证升级后调用链与冒烟仍可用；旧版基线目录不自动删除。
- **P2 统一适配 / 任务配方起步**：新增 `core/tool_runtime.gd`（`CsToolRuntime`），收拢 4 个工具的定位/契约描述（阶段、许可、来源、更新方式、可用二进制），并提供 5 个任务配方入口：`sculta_eval` / `hullyeah_process` / `bonedry_rig` / `smoke_all` / `diagnostics`，委托现有 `ScultaBridge` / `CsToolUpdateManager`，不重写旧桥、不改面板。大面板 UI 拆分留待后续版本。
- **测试**：新增 `tests/tool_update_test.gd/.tscn`（1280×720 与 1920×1080 实窗均 **98 PASS / 0 FAIL**，EXIT=0，每轮 2 张实窗截图）；`compile_check` 34/34；旧 `v22_feature_test` 144 PASS / 1 FAIL（仅既有队列帧间隔性能断言，本轮 1561–1646 ms 对阈值 <1500 ms，未改阈值）；旧 `artpack_dir_test` 66 PASS / 0 FAIL；主工程回归 574 通过 / 0 失败 / 0 跳过；打包 `dist/character-studio-v2.3.0.zip`（311 文件，禁词扫描通过，不含 `tools/` 外部工具二进制）。
- **改造前快照**：工程外备份目录 `备份/2026-12-20_工具自动更新/` 与 E 盘同名备份（各 234 文件，含 v2.2.1 全量 addon、文档与打包脚本），两份 README 已登记用途/还原方式/“整个项目验收完成后整体删除”；本版只读/写入 staging、backup 与 user state，不覆盖旧 legacy 工具目录。

## v2.2.1 新增（ArtPack 统一目录）

- **三子页共用一棵一级/二级目录树**：ArtPack 顶部只保留一棵「全部目录 / 一级目录（游戏·项目）/ 二级目录（场景·角色·版本）/ 资源包」树，**资源槽、资源包、提示词库**三个子页都看得到并跟随选择；启动默认停在「全部目录」根节点，提示词库不会被激活包的目录筛空。
- **提示词库按目录管理**：去掉旧的两个下拉筛选，改为跟随左侧树；提供【归入左侧选中目录】按钮（保存/收藏/归入按钮固定在编辑列底部，不需滚到底）；卡片的一级/二级目录字段仍可手工编辑。资源包按左侧选中目录新建/导入，支持【移动当前包到此目录】；树节点合并统计「包数·卡数」，目录里有包或提示词卡时拒删，只剩默认目录不可删。
- **目录上下文三页可见**：资源槽页顶部显示当前激活包与所属目录；资源包页顶部显示当前包在统一目录中的位置；提示词页左上显示当前目录筛选范围。
- **数据迁出临时目录**：资源包库与用户提示词库改存到工程持久化目录 `assets/art/character_studio_artpack/`（`library.json`、`packs/<id>/`、`prompts_user.json`，带 `.gdignore` 避免 Godot 当资产导入）；首次打开自动从旧 `build/stage_studio/artpack/` 与 `addons/character_studio/artpack/prompts/user/library.json` **复制迁移一次**，旧文件保留不动可回退。
- **测试**：新增 `tests/artpack_dir_test.gd/.tscn`，实窗 **66 PASS / 0 FAIL**（1920×1080 与 1280×720 均通过），6 张实窗截图 `build/stage_studio/v221_test/`；发布包 `dist/character-studio-v2.2.1.zip` 302 文件 / 16,768 KB（禁词扫描通过）。

## v2.2.0 新增（外部生态整合 + 规范化）

- **真骨骼绑定与真骨骼烘焙**：用本机 BoneDry 0.2.0 给阿禾、顾婶的中模绑定 20 骨骼人台并导出 `*_rigged.godot.glb`（含 idle / walk / run clip）；烘焙器自动发现 `AnimationPlayer`、逐帧 `seek` 实拍，`manifest.json` 如实写 `motion_mode="rigged_skeletal_clips"`、`source="rigged_glb"`；无骨骼 GLB/中模仍走旧的程序化步态，不混写。
- **Godot 即用导出**：`<role>.tres`（`SpriteFrames`，动画名 `<动作>_<方向>`，`walk_down` 6 帧 / 8fps / 循环）、`<role>_preview.tscn`（`AnimatedSprite2D`）、`frames_meta.json`；保留旧的 `down/up/left/right.png`、横条、逐帧、`still.png`、`walk_preview.png`。
- **烘焙参数与可选风格**：单格 standard 192×288 / high 256×384 / small 128×192、4/8 方向、painted/pixel、逐动作帧数与 fps、边距、超采样 1–4、相机俯仰、主光方位/高度、Auto-fit、是否使用真骨骼；8192px 图集上限保护（超限拒绝并报尺寸）。
- **批量任务队列**：串行执行「建模+Hullyeah+安装 / 真骨骼绑定 / 烘焙」，逐项状态、进度、耗时；单项失败不影响后续；结束落盘 `build/stage_studio/jobs/jobs_<时间戳>.json`；取消=当前项跑完后停止。
- **舞台模块库**：`stage/module_library.gd` + `stage/presets/modules_default.json`，舞台 `Modules` 分组按预设放置 4 件 GLB（云溪铺面、青石牌坊、茶摊、红灯笼），面板可单独显隐、重载、总开关；铺面优先用碰撞场景，其余 AABB 盒兜底，缺件隔离并回退原有程序化舞台；导出 PNG/`.tscn` 含已启用模块。
- **资产历史与回退**：舞台模型覆盖前把旧 GLB 备份到 `build/stage_studio/model_history/<name>/<时间戳>.glb` 并写 `history.json`；烘焙前快照两个输出目录；面板显示当前版 vs 上一版读数与 sha256 前 12 位，可一键【回退上一版】（只动插件产物，不碰工程备份）。
- **规范化 / 模块化**：新增 `core/`（`paths`、`result`、`manifest_io`、`process_runner`、`tool_locator`、`model_history`、`job_queue`、`ctex_writer`）；`plugin.cfg` 为唯一版本源；`tools_manifest.json` 记录外部工具版本与 sha256 基线；`THIRD_PARTY_NOTICES.md` 列明外部进程工具 / 思路借鉴 / 自研边界。
- **ArtPack 一二级目录**：资源包页左侧按「一级目录（项目）/ 二级目录（资源包）」树管理，提示词库卡片带一级/二级目录字段并可筛选，便于按游戏或批次分开存放。

## 五个工坊（前四个为旧页签，第五个为独立入口）

- **角色工坊**：左栏为 `成品汇总` + `旧版 2D 模板` 目录树与动作树；选 3D 烘焙成品时中栏按实际单格尺寸动态适配（适应窗口/100%/缩放/播放/单步/变速/锚点），右栏显示来源/规格/产物齐全度/校验与【去建模·烘焙继续制作】；选旧模板时保留原 64×96、4× 预览、脚圈与旧校验/命令；右侧 3D 预览（阿禾 `35,215` 面 / 顾婶 `38,489` 面参数化中模 JSON 桥）、三档光照（晨光/暮光/夜灯）、三档背景、拖拽旋转、滚轮缩放、右键重置、外部 GLB 槽优先。
- **舞台工坊**：云溪主街 3D 舞台（固定种子 `20261219`；正交斜俯视）、三套预设 `morning` / `dusk` / `rain_night`、参数滑杆、内容开关（含【舞台模块】GLB 总开关与逐项模块开关）、种子重排、预设 JSON 保存/加载、导出 1920×1080 PNG、保存自动重建的 `.tscn`、预算读数。
- **资源包 · 提示词（ArtPack）**：左侧为三个子页共用的统一一级/二级目录树；
  - **资源槽**：顶部显示当前激活包与所属目录；21 个槽位，1×1 原图 + 3×3 平铺 + PBR 材质球；导入 PNG/GLB 校验、清空、重新校验、登记入包；不合规黄字警告、损坏文件拒绝并回退兜底。
  - **资源包**：顶部显示当前包所属目录；`pack.json` 清单（files 的路径/类型/大小或面数/sha256、slots 绑定）；新建/保存/校验/导出导入 `.guofengpack.zip`/还原默认；新建与导入按左侧选中目录落位，可把当前包移动到选中目录；坏包（路径穿越、sha256 不符、缺文件）拒绝且不改现有槽位。
  - **提示词库**：**13 张内置国风 2.5D 配方卡**（含三视图 / 行走图规范 / 江南水乡场景 / 灯笼摊），按左侧统一目录筛选/归入；「使用 / 编辑 / 拼装 / 结果回填」四视图；全文搜索、最近使用、变量记忆、完整中英文提示词复制、拼装方案、结果图登记与一键写入资源槽（保留来源链）；支持从当前卡直接【用 AI 生成…】。
- **建模·烘焙**：
  - **Sculta 建模**：4 套 `.sculta` 模板（云溪铺面 A / 檐下红灯笼 / 青石牌坊 / 云溪茶摊）→ Sculta 0.4.7 CLI 生成 GLB + PNG；四视图 `front/right/top/iso`；Hullyeah 网格整理 + 碰撞壳（`_ready.glb` / `_collision.tscn` / `_hull.png`）；写入舞台模型槽前自动快照旧模型，面板显示模型历史并可回退。
  - **3D→2D 烘焙**：透明底 SubViewport 正交实拍，默认 192×288 单格、4 向、painted、idle 4f@6fps / walk 6f@8fps / run 6f@12fps；可选 128×192 / 256×384 / 384×576 / 512×768 / 自定义 64–512×64–768，实时图集预估与 8192px 超限拒绝；常用区/高级参数折叠、批量队列与历史折叠（功能全保留）；输出到 `build/stage_studio/sprite_bake/<role>/` 与 `assets/art/character_studio_bake/<role>/`（`.tres` / `_preview.tscn` / `frames_meta.json` / 图集 PNG + ctex）；面板有真骨骼绑定按钮、烘焙历史对比与回退，完成后自动刷新角色成品汇总索引。

- **随机人物工坊（独立第五入口）**：`paperdoll/` 模块；左列 8 母版与已保存人物、中间四向静态预览与叠加层、右列默认区间卡 + 12 常用参数 + 34 部件槽（腿部 10 槽独立）+ 完整检查器；导出四向透明 PNG、2×2 预览拼图、角色 JSON 与说明；R1 不含动画帧与影子图。

## 目录

```
addons/character_studio/
├─ plugin.cfg / plugin.gd          插件入口（主屏 + 工具菜单）；plugin.cfg 为唯一版本源
├─ workshop_root.gd                v2.5 统一壳层（左导航 + 顶栏 + 底部任务条 + 指南 + AI 覆盖层）、角色 3D 预览页、工具自检入口
├─ ui/cs_ui_kit.gd                 v2.5 公共 UI 组件（色板 / 卡片 / 按钮 / 标签 / 步骤条 / 空状态）
├─ ai/                             v2.5 可选 AI 通用接口
│   ├─ ai_settings.gd              user:// 设置与密钥打码
│   ├─ ai_bridge.gd                B1 调用层：校验 / 任务 / 进度 / 取消 / 重试 / 错误归一 / 历史
│   ├─ ai_provider_mock.gd         本地模拟器（不联网，标注 AI 模拟）
│   ├─ ai_provider_openai_image.gd OpenAI 兼容适配器（文生图 + 提示词润色）
│   ├─ ai_backfill.gd              B2 回填层：AI 结果记录与来源链
│   └─ ai_panel.gd                 AI 窗口（设置 / 生成 / 结果回填 / 最近任务）
├─ core/                           v2.2 基础设施（不含 UI）
│   ├─ paths.gd                    路径与插件版本读取
│   ├─ result.gd                   统一返回结构 {ok, code, message, data, log}
│   ├─ manifest_io.gd              原子写、JSON、sha256
│   ├─ process_runner.gd           同步 / 后台线程子进程执行
│   ├─ tool_locator.gd             Node/Sculta/Hullyeah/BoneDry 定位、版本、sha256 诊断（优先 current/）
│   ├─ tool_manifest.gd            v2.3 清单 schema 2 校验 / 版本比较 / npm 与 GitHub Release 解析
│   ├─ tool_update_manager.gd      v2.3 检查/校验/解包/冒烟/备份/替换/回滚核心（不依赖 UI）
│   ├─ tool_update_net.gd          v2.3 HTTPRequest 协程网络层
│   ├─ tool_update_dialog.gd       v2.3 工具自检 · 更新/回滚弹窗
│   ├─ tool_runtime.gd             v2.3 统一适配器契约 + 任务配方（委托旧桥）
│   ├─ character_summary.gd        v2.4 角色成品汇总索引（烘焙成品 + 旧版 2D 模板 → index.json）
│   ├─ model_history.gd            舞台模型与烘焙快照 / 对比 / 回退
│   ├─ job_queue.gd                串行批量队列 + 报告落盘
│   └─ ctex_writer.gd              无损 PNG→ctex 写入
├─ rig3d/role_rig_bridge.gd        BoneDry 真骨骼绑定（脚本生成、异步准备/收尾）
├─ sculta/                         Sculta 建模桥 + 建模/烘焙面板 + templates/*.sculta、biped_walk.bd
├─ bake3d/sprite_baker.gd          3D→2D 实拍烘焙器（真骨骼/程序化、参数、SpriteFrames 导出）
├─ studio_panel.gd                 v2.4 角色工坊（成品汇总/旧模板目录 + 动态画布预览 + 规格校验）
├─ roles/ templates/ sheets/       角色/模板/随包示例图集
├─ role3d/                         角色 3D 预览（role_preview、mesh_bridge、shader）
├─ stage/
│   ├─ stage_panel.gd              舞台工坊 UI（含模块开关）
│   ├─ stage_world.gd              云溪主街生成/重建 + Modules 分组
│   ├─ module_library.gd           v2.2 舞台 GLB 模块加载/显隐/物理/缺件隔离
│   ├─ stage_lighting.gd           三套光照/后处理/粒子
│   ├─ stage_materials.gd          材质与槽位兜底
│   ├─ preset_store.gd             预设 JSON 存取
│   ├─ presets/                    三套光照预设 + modules_default.json
│   └─ shaders/ textures/ signs/ samples/
├─ vector3d/                       v2.6 矢量设定（标准四格模板 / SVG 检查 / 输入图导出 / 资产存储 / GLB 预览 / 子页面板）
├─ paperdoll/                      v2.8 随机人物工坊 R2（library/ 8 母版/8 色板/部件库、spec/ 67 参数与角色档案、parts/ 槽位与兼容规则、formula/ F1–F15 + 6 套脸型母版多母版混合/平滑躯干/曲线腿/手型、motion/ 7 套动作 × 6 帧姿态库 + 四向动画导出器、render/ 二维矢量平涂四向渲染与遮挡层次、ui/ 面板与动作帧预览）
├─ artpack/                        资源包·提示词（统一一二级目录 / 持久化迁移 / pack.json / prompt_workbench.gd / 四视图工作台 / 13 张内置卡）
├─ THIRD_PARTY_NOTICES.md / tools_manifest.json
└─ tests/                          compile_check / paperdoll_*_test（7 个 R1 测试 + 5 个 R2 测试：r2_head_render / r2_formula / r2_motion / r2_export / r2_ui）/ v26_vector3d_test / v25_t1_t3_test / v25_t4_test / v25_t5_test / character_summary_test / v22_feature_test / tool_update_test / artpack_dir_test / ...
```

## 命令与测试（工程根目录执行）

```powershell
python tools/package_character_studio.py        # 打 zip → dist/releases/character-studio-v<plugin.cfg 版本>.zip（当前 v2.8.2）
godot --headless --path . --script res://addons/character_studio/tests/compile_check.gd
godot --headless --path . --script res://addons/character_studio/tests/paperdoll_schema_test.gd
godot --headless --path . --script res://addons/character_studio/tests/paperdoll_guard_test.gd
godot --headless --path . --script res://addons/character_studio/tests/paperdoll_formula_test.gd
godot --headless --path . --script res://addons/character_studio/tests/paperdoll_leg_test.gd
godot --headless --path . --script res://addons/character_studio/tests/paperdoll_part_rules_test.gd
godot --headless --path . --script res://addons/character_studio/tests/paperdoll_determinism_test.gd
godot --path . --resolution 1280x720 --script res://addons/character_studio/tests/paperdoll_r1_ui_test.gd
godot --path . --resolution 1920x1080 --script res://addons/character_studio/tests/paperdoll_r1_ui_test.gd
godot --headless --path . --script res://addons/character_studio/tests/paperdoll_r2_formula_test.gd
godot --headless --path . --script res://addons/character_studio/tests/paperdoll_r2_motion_test.gd
godot --headless --path . --script res://addons/character_studio/tests/paperdoll_r2_export_test.gd
godot --path . --resolution 1280x720 --script res://addons/character_studio/tests/paperdoll_r2_ui_test.gd
godot --path . --resolution 1920x1080 --script res://addons/character_studio/tests/paperdoll_r2_ui_test.gd
godot --path . --windowed --resolution 1280x720 --script res://addons/character_studio/tests/v26_vector3d_test.gd
godot --path . --windowed --resolution 1920x1080 --script res://addons/character_studio/tests/v26_vector3d_test.gd
godot --path . --windowed --resolution 1280x720 --script res://addons/character_studio/tests/v25_t1_t3_test.gd
godot --path . --windowed --resolution 1920x1080 --script res://addons/character_studio/tests/v25_t1_t3_test.gd
godot --path . --windowed --resolution 1280x720 --script res://addons/character_studio/tests/v25_t4_test.gd
godot --path . --windowed --resolution 1920x1080 --script res://addons/character_studio/tests/v25_t4_test.gd
godot --path . --windowed --resolution 1280x720 --script res://addons/character_studio/tests/v25_t5_test.gd
godot --path . --windowed --resolution 1920x1080 --script res://addons/character_studio/tests/v25_t5_test.gd
godot --path . --windowed --resolution 1920x1080 --script res://addons/character_studio/tests/character_summary_test.gd
godot --path . --windowed --resolution 1280x720 --script res://addons/character_studio/tests/character_summary_test.gd
godot --path . --windowed --resolution 1920x1080 res://addons/character_studio/tests/tool_update_test.tscn -- --outdir res://build/stage_studio/v230_test_1920
godot --path . --windowed --resolution 1280x720 res://addons/character_studio/tests/tool_update_test.tscn -- --outdir res://build/stage_studio/v230_test
godot --path . --windowed --resolution 1920x1080 res://addons/character_studio/tests/artpack_dir_test.tscn
godot --path . --windowed --resolution 1280x720 --script res://addons/character_studio/tests/v22_feature_test.gd
godot --path . --windowed --resolution 1920x1080 res://addons/character_studio/tests/sculta_bake_capture.tscn
godot --path . --resolution 1920x1080 res://addons/character_studio/tests/workshop_ui_capture.tscn -- --mode ui
cmd /c tools\build-and-test.cmd
```

v2.8.2 实测（2026-12-20）：`compile_check` **68/68**（EXIT=0）；新增 `paperdoll_r2_head_render_test` **9/0**；`paperdoll_r2_formula_test` **61/0**、`paperdoll_r2_motion_test` **43/0**、`paperdoll_r2_export_test` **76/0**、`paperdoll_r2_ui_test` 1280×720 与 1920×1080 均 **64 PASS / 0 FAIL**（EXIT=0，各 11 张真窗截图，截图中版本已为 v2.8.2；输出与报告在 `build/stage_studio/paperdoll_test/r2/`、新日志 `r2_headfix_logs/`、旧日志 `r2_logs/` 与旧证据 `r2_archive_v281/` 保留）；R1 六套复跑 `schema 43/0、guard 42/0、formula 63/0、leg 26/0、part_rules 46/0、determinism 26/0`（输出 `r2_headfix/r1/`，`r1/` 未覆盖）；R1 UI 兼容副本 1280/1920 均 **95/0**（`r2_headfix/compat_r1/`）；旧回归 `v25_t1_t3` **50/0**、`v25_t4` **39/0**、`v25_t5` **81/0**、`character_summary` **117/0**、`v26_vector3d` **93/0**（均 EXIT=0）；`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败仍为既有队列主线程帧间隔 <1500ms 性能断言 1682ms，阈值未改、失败日志保留）
v2.8.1 实测（2026-12-20）：`compile_check` **68/68**（EXIT=0）；`paperdoll_r2_formula_test` **61/0**、`paperdoll_r2_motion_test` **43/0**、`paperdoll_r2_export_test` **76/0**、`paperdoll_r2_ui_test` 1280×720 与 1920×1080 均 **64 PASS / 0 FAIL**（EXIT=0，各 11 张真窗截图、新增 `10_skeleton_up_raise.png` / `11_skeleton_left_injured_hold.png`；输出与报告在 `build/stage_studio/paperdoll_test/r2/`、新日志 `r2_fix_logs/`、旧日志 `r2_logs/` 保留）；R1 六套 headless 复跑 `schema 43/0、guard 42/0、formula 63/0、leg 26/0、part_rules 46/0、determinism 26/0`；R1 UI 兼容副本 1280/1920 均 **95/0**（`r2/compat_r1/`，R1 正式证据 `r1/` 未覆盖）；旧回归 `v25_t1_t3` **50/0**、`v25_t4` **39/0**、`v25_t5` **81/0**、`character_summary` **117/0**、`v26_vector3d` **93/0**（均 EXIT=0）；`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败仍为既有队列主线程帧间隔 <1500ms 性能断言 1521ms，阈值未改、失败日志保留）
v2.8.0 实测（2026-12-20）：`compile_check` **68/68**（EXIT=0）；R2 测试 `paperdoll_r2_formula_test` **61/0**、`paperdoll_r2_motion_test` **41/0**、`paperdoll_r2_export_test` **75/0**、`paperdoll_r2_ui_test` 1280×720 与 1920×1080 均 **53 PASS / 0 FAIL**（EXIT=0，各 9 张真窗截图、`ui_export_1280|1920/` walk/cane 导出样本；输出与报告在 `build/stage_studio/paperdoll_test/r2/`、日志 `r2_logs/`）；R1 六套 headless 复跑 `schema 43/0、guard 42/0、formula 63/0、leg 26/0、part_rules 46/0、determinism 26/0`；R1 UI 兼容副本 1280/1920 均 **95/0**（`r2/compat_r1/`，R1 正式证据 `r1/` 未覆盖）；旧回归 `v25_t1_t3` **50/0**、`v25_t4` **39/0**、`v25_t5` **81/0**、`character_summary` **117/0**、`v26_vector3d` **93/0**（均 EXIT=0）；22_feature_test **144 PASS / 1 FAIL**（唯一失败仍为既有队列主线程帧间隔 <1500ms 性能断言，阈值未改、失败日志保留）
v2.7.0 实测（2026-12-20）：`compile_check` **65/65**（EXIT=0）；`paperdoll_schema_test` **43/0**、`paperdoll_guard_test` **42/0**（含 8 母版 × 67 参数软/硬端点各 1072 例全过与极端组合拦截）、`paperdoll_formula_test` **63/0**、`paperdoll_leg_test` **26/0**（10 个腿槽逐项换件像素差异）、`paperdoll_part_rules_test` **46/0**、`paperdoll_determinism_test` **26/0**；`paperdoll_r1_ui_test` 1280×720 与 1920×1080 均 **95 PASS / 0 FAIL**（EXIT=0，各 7 张实窗截图、导出样本 7 文件、报告与日志归档 `build/stage_studio/paperdoll_test/r1/`）；旧回归 `v25_t1_t3` **50/0**、`v25_t4` **39/0**、`v25_t5` **81/0**、`character_summary` **117/0**、`v26_vector3d` **93/0**（均 EXIT=0）；`v22_feature_test` **144 PASS / 1 FAIL**（既有队列主线程帧间隔 <1500ms 性能断言，本轮 2412ms，阈值未改、失败日志保留）；证据 8 母版×四向、50 种子联系表、12 极限样张全部生成并通过严格校验。
v2.6.0 实测（2026-12-20）：`compile_check` **49/49**（EXIT=0）；新增 `v26_vector3d_test` 1280/1920 均 **68 PASS / 0 FAIL**（EXIT=0，各 13 张实窗截图 + 报告 `build/stage_studio/v260_test_1280|1920/`；覆盖模板/检查反例/导出器/存储/模拟 GLB、人物与物件 UI 全流程、3D 预览、错误态、AI 窗口图生 3D 与带回烘焙页）；旧回归 `v25_t1_t3_test` 1280/1920 均 50/0；`v25_t4_test` 1280/1920 均 39/0；`v25_t5_test` 1280/1920 均 81/0；`character_summary_test` 1280/1920 均 117/0；`artpack_dir_test` 66/0；`tool_update_test` 98/0；`v22_feature_test` 144 PASS / 1 FAIL（唯一失败仍为既有“队列运行期间主线程最大帧间隔 <1500ms”性能断言，本轮 2038ms，阈值未放宽；日志 `build/stage_studio/v260/logs/`）。
v2.5.0 实测（2026-12-20）：`compile_check` **43/43**（EXIT=0）；`v25_t1_t3_test` 1280/1920 均 **50 PASS / 0 FAIL**；`v25_t4_test` 1280/1920 均 **39 PASS / 0 FAIL**（各 5 张实窗截图，`build/stage_studio/v250_t4_test_1280|1920/`）；`v25_t5_test` 1280/1920 均 **81 PASS / 0 FAIL**（各 5 张实窗截图，`v250_t5_test_1280|1920/`；本地模拟器 + OpenAI 适配器纯函数，未真实联网）；`character_summary_test` 1280/1920 均 **117 PASS / 0 FAIL**；`artpack_dir_test` 1280 **66 PASS / 0 FAIL**；`tool_update_test` 1280 **98 PASS / 0 FAIL**；`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败为既有“队列运行期间主线程最大帧间隔 <1500ms”性能断言，本轮 1770/2597ms，阈值未放宽；旧版失败日志保留 `v250_final_v22_1280*.log`）；重绑重烘阿禾/顾婶后 `assets/art/character_studio_bake/index.json` 为 `baked_ok=2 / baked_issue=0 / legacy_ok=1`；打包 `dist/releases/character-studio-v2.5.0.zip`。
v2.4.0 实测（2026-12-20）：`compile_check` **35/35**，EXIT=0；新增 `character_summary_test` 在 1280×720 与 1920×1080 均 **117 PASS / 0 FAIL**（EXIT=0，各 5 张实窗截图，输出 `build/stage_studio/v240_test/` 与 `build/stage_studio/v240_test_1280/`；首轮因 TreeItem 误用 `.text` 属性失败 5 项，改 `set_text/get_text` 后复跑全过，失败日志保留）；旧 `v22_feature_test` **144 PASS / 1 FAIL**（唯一失败为既有队列主线程最大帧间隔断言 1579ms 对阈值 <1500ms，未改阈值）；`tool_update_test` 1280×720 **98 PASS / 0 FAIL**；`artpack_dir_test` **66 PASS / 0 FAIL**；主工程 `build-and-test.cmd` **574 通过 / 0 失败 / 0 跳过**（首轮 573/574 因 `project.godot` 缺两行显示键，补回后复跑通过，两条日志均保留）；打包 `dist/character-studio-v2.4.0.zip`（320 个文件，禁词扫描通过，不含 `tools/` 外部工具二进制；字节数/SHA-256 与 F/E 备份留档见 `docs/12` 第十九节与备份 README）。
v2.3.0 实测（2026-12-20）：`compile_check` 34/34；`tool_update_test` 1280×720 与 1920×1080 均 **98 PASS / 0 FAIL**（EXIT=0），覆盖真实清单校验/解析、真实 4 工具只读自检、真实三工具冒烟、真实联网检查三更新源均最新、fixture 沙盒的锁定/sha256 不符/缺摘要/白名单外域名/zip-slip/冒烟失败/替换后版本不符自动回滚/zip 与 tgz 升级/备份/回滚/状态持久化/统一适配器配方与实窗截图；`artpack_dir_test` **66 PASS / 0 FAIL**（1280×720 复跑）。`v22_feature_test` **144 PASS / 1 FAIL**（唯一失败为旧有队列主线程最大帧间隔断言：本轮 1646 / 1561 / 1639 ms 对阈值 <1500 ms；首轮另有两条旧 generator 版本断言随 2.3.0 同步更新，失败日志均保留未删）。  
v2.2.1 实测（2026-12-20）：`compile_check` 29/29；`artpack_dir_test.tscn` **66 PASS / 0 FAIL**（1920×1080 与 1280×720 均通过，EXIT=0），覆盖持久化迁移、统一树、目录新建/删除保护、提示词筛选与归入、包新建/移动、重启读回与测试数据清理，报告 `build/stage_studio/v221_test/v221_dir_report.txt` 与 6 张实窗截图。  
v2.2 实测（2026-12-20，AMD RX 6750 XT）：`compile_check` 29/29；`v22_feature_test` **145 PASS / 0 FAIL**，EXIT=0，队列 9 项（4 模板 + 1 坏 + 2 绑定 + 2 烘焙）16.08 s，成功 8 / 失败 1（隔离）/ 取消 0；旧 `sculta_bake_capture` 69 PASS / 0 FAIL；主工程回归 574 通过 / 0 失败 / 0 跳过；zip `dist/character-studio-v2.2.0.zip` 287 文件 / 16,593 KB。

## 如实限制

- v2.9.0 如实边界：3D 生产线仍是“外部 GLB + 现有自动绑定 + 三渲二烘焙 + 声明式组装协议”，**没有内置 3D 发型/服装/鞋/配饰模型资产库**，`assembly_spec.gd` 的穿模检查是参数级预警不是逐顶点几何实测；外部角色库未做骨骼命名规范与 Mixamo 映射、静态回退只在有 clip 时切换；2D 立绘 `portrait2d/` 是分层 PNG 合成试点，不含自动 Live2D/3D 三渲二立绘生成、PSD 自动拆层、Inochi2D/iki/LivePortrait 实测；随机人物 UI 的独立影子层导出默认关闭（预览影子默认开），需点【导影】或 API `shadow=true`；`artpack_dir_test` 与 `tool_update_test` 本轮未复跑。旧 R1/R2 存档与默认 34 文件导出的新字段为向后兼容追加。

- 角色中模为**参数化图元**拼装（35k/38k 三角面），风格化手办/陶俑级，**不是写实高模**；BoneDry 自动蒙皮为通用双足人台，在 Q 版比例上的肩/袖/裙摆变形仍较粗，真正上线前需要人工挑帧或后续自研按部件权重。
- `style="pixel"` 目前是「低分辨率渲染 + 最近邻放大」的像素化，**未实现**调色板量化 / Bayer 抖动 / 描边 shader；`style="painted"` 为默认。
- 角色工坊动态画布默认按「适应窗口」缩放并设 4× 上限（旧 64×96 仍为 4×），可切 100% 或手动 12.5%–800% 缩放；适应窗口不改变实际烘焙像素，只影响预览显示尺寸。
- 成品汇总只读取 `build/stage_studio/sprite_bake/`、`assets/art/character_studio_bake/`、`roles/`、`templates/` 的现有文件，不自动修复缺失图集或 SpriteFrames；缺项以红字/提示列出，旧 `rig-gen` 命令仍需旧模板模式手动复制。
- 烘焙页新增 `384×576`、`512×768` 与自定义 `64–512 × 64–768` 单格，但图集仍受 8192px 单边上限约束（按单格宽×最多帧数、单格高×动作数预估）；本轮未实拍大尺寸整轮示例，真实出图时间会随像素面积近似平方增长。
- 8192px 保护按「单格宽 × 单方向最大帧数」与「单格高 × 动作数」估算；超限直接拒绝导出并报出尺寸；4 向与 8 向分别输出各方向图集。
- 批量队列在首次加载新角色模型/首帧渲染时主线程仍有一次约 0.4–1.5 s 的加载卡顿（实测 1453 ms 为单次最大值），非逐帧冻结；未做到绝对零卡顿。
- 像素风/法线高光贴图导出（P2）、拖拽摆放 gizmo、Godot 运行时舞台、Blender 依赖不在本版范围。
- 外部工具自动更新如实边界：只采用 stable 通道且上游必须提供 sha256（GitHub）或 shasum（npm）；上游缺摘要会拒绝自动安装并提示手动升级；npm 摘要仅用 `dist.shasum`（SHA-1），不验证 `integrity` 的 sha512；`auto` 模式只在用户打开工具自检弹窗并检查时逐个升级，不是后台常驻守护进程；tgz 解包依赖系统 `tar`；升级备份只保留每个工具最近一版可回滚，更早备份不自动轮转；zip 中不包含第三方工具二进制。
- P2 只落地统一契约与任务配方入口（`CsToolRuntime`），旧面板内部实现尚未拆分；`auto` 模式未做无人值守后台定时检查。
- AI 通用接口如实边界：第一版内置“本地模拟器 + OpenAI 兼容（文生图 / 提示词润色）”，图生图只有本地模拟器支持；OpenAI 适配器本轮以纯函数验证请求体/响应解析/HTTP 401/404/429/5xx 错误归一并用缺配置真实失败路径验证，未使用真实 API Key 联网出图，实际出图质量/延迟/额度取决于用户选择的服务商与模型；图生 3D 只有本地模拟器（占位方块 GLB），真实 3D 厂商适配器未接；“自动写入资源槽”为可选开关，默认只自动登记到结果图册，写槽会覆盖槽内文件（可在资源槽页清空回退）；本地模拟结果带底边斜纹并标注“AI 模拟”，不冒充真实作品。
- 矢量设定（v2.6）如实边界：不做插件内自由矢量画板、不做 AI 厚涂图自动转矢量；真实图生 3D 厂商未接，只能手动导入外部 GLB 或用本地模拟器跑通登记/预览/来源链；外部 GLB 不自动注入现有自动烘焙角色列表（带回烘焙页仅记录路径与边界说明，现有自动烘焙仍用内置角色与绑定源）；Godot SVG 渲染不读 `<text>`，插件内设定稿预览看不到模板文字说明（用矢量软件打开 `sheet.svg` 可见；四格顺序已在预览标题标明）；导出 PNG 为 2×（800×1600/视角），SVG 渐变/蒙版/滤镜可能被 Godot 忽略或仅给提醒。
- 随机人物工坊（v2.8 R2）如实边界：二维矢量平涂参数底模 + 7 套动作模板 × 4 向 × 6 帧 @8fps 的骨架姿态动画与四向帧导出（单帧 PNG / 精灵表 / SpriteFrames `.tres` / 预览 `.tscn` / `frames_meta.json`），**不是** 3D 模型演算；**不含**影子图（留 R3）、批量抽屉、完整角色包、自定义动作曲线编辑器；R1 静态四向、存档与旧 NPC 素材保持兼容；R1 旧档载入后外观按 R2 新人体公式重绘，需点【迁移当前 R1 旧档为 R2】再保存才成为 R2 新档。
- 行走图步态修复为“朝向对齐 + 蒙皮权重细化”的刚性分段迈步（4 向 6 帧），仍不是写实级蒙皮；大幅裙摆/长袖动作可能仍需人工挑帧。
- 主工程 `project.godot` 的插件开关/默认显示键若被 Godot 编辑器保存时删除，需补回 `window/stretch/aspect="keep"` 与 `window/handheld/orientation=0`（否则旧 C# 测试 573/574）。
- 备份目录（工程外的「备份」与 E 盘 `elin_backup`）不属于工程，整个项目验收完成后整体删除（见备份 README）。

## 版本

- v2.9.0（2026-12-21）：v2.9 底座 + v3.0 3D 起步 + v3.1 立绘分层试点——修侧视短发后脑露肤（限制脸后安全带不侵脸颊）与腰带正背同款；CharacterSpec v2 扩展段/哈希/迁移；影子模块（矢量椭圆/动作覆写/独立导出/合成/运行时 CharacterShadow）；5 档帧率与 12/24/30/60fps 关键姿态插值；导出 1–6×、超采样 1–3、多页图集与跨页 SpriteFrames、预检；四套 2D 风格与 7 表情（新增 fx_sweat/fx_anger）；3D 外部角色库、三渲二预设、8 动作同名映射（默认只勾前三种）、3D 组装/适配/穿模预警/配色协议、CharacterSprite 运行时；2D 立绘 PNG 分层协议与导出；`compile_check` 79/0，v29 81/0、v30 组装 34/0、v31 立绘 33/0，R1/R2 回归与 1280/1920 真窗通过（v22 145/0）。如实边界见上。
- v2.8.2（2026-12-20）：随机人物工坊 R2.8.2 头部渲染全面修复——`style` 短名读取修好 6 发型/4 帽子/发饰（此前全退化成普通发盖且帽饰不画）；删除披发侧视前挂发条、书生巾正面飘带改背面/侧面；木簪空引用修复；发饰对齐顶髻；斗笠侧视对称锥形；胡茬改实色点在正/左/右可见；新增头部专项回归 9/0；`compile_check` 68/68，R2 61/43/76/64+64 全过，R1 六套、R1 UI 兼容与旧回归保持（`v22_feature_test` 仍 144/1 性能断言）。
- v2.8.1（2026-12-20）：随机人物工坊 R2.8.1 复查修复——动作骨架叠加与渲染对齐（背面不镜像、躯干/头随姿态）；拄拐/扶墙自动手杖接管右手、不再叠画锄头等原手持物；UI 新增 1×–4× 比例、自定义 `res://` 目录与【导出全部 7 个动作】；动作模式拖参数滑杆即时重算当前帧并保留姿态；导出失败清理新建目录、`character_spec.json` 写失败报错、`export_all_actions` 返回实际 `base_dir`；`compile_check` 68/68，R2 测试 61/43/76/64+64 全过，R1 六套、R1 UI 兼容与旧回归保持。
- v2.8.0（2026-12-20）：随机人物工坊 R2——修掉衣服/头饰/背挂/头发穿透脸部与正面杂线；6 套脸型母版与多母版混合曲线轮廓、四眼型/七手型/曲线腿/平滑躯干的新人体公式；骨架扩至核心 20/全部 60 关键点、7 套动作 × 4 向 × 6 帧 @8fps；动作下拉/播放/暂停/逐帧/点中央切帧/方向切换；导出单帧 PNG + 四向精灵表 + 总表 + SpriteFrames `.tres` + 预览 `.tscn` + `frames_meta.json`；R1 旧档只读兼容与一键迁移；`compile_check` 68/68，R2 四套新测试 61/41/75/53+53 全过，R1 六套与 R1 UI 兼容复跑全过。
- v2.7.0（2026-12-20）：新增独立第五入口「随机人物工坊」R1——67 参数化 2D 矢量平涂底模、8 母版/8 色板、登记部件 171 件与腿部 10 独立槽、F1–F15 公式、默认区间默认开启可单参解除但硬区间不可越过、四向静态预览与 PNG/JSON 导出、保存/载入/坏档拒收；7 个新测试与 5 套旧回归通过；`compile_check` 65/65。
- v2.6.0（2026-12-20）：建模·烘焙新增「① 矢量设定」子页——标准四格 SVG 模板、SVG 导入检查、导出 3D 输入图（800×1600 白底）、资产清单与来源链、手动导入 GLB 与 3D 预览、AI 通用接口新增 `image_to_3d`（本地模拟器产出占位方块 GLB 并显式标注）；`compile_check` 49/49，新增 `v26_vector3d_test` 68/0（1280/1920），旧回归保持。
- v2.5.0（2026-12-20）：新手友好重构（统一壳层 + 指南 + 舞台/建模烘焙分级）；提示词四视图工作台（使用/编辑/拼装/结果回填 + 13 张内置卡）；可选 AI 通用接口（B1 调用层 + Mock/OpenAI 兼容适配器 + B2 回填 + 来源链）；行走图步态朝向修复；路径规范化与清理；打包器输出 `dist/releases/`；`compile_check` 43/43。
- v2.4.0（2026-12-20）：角色工坊成品汇总目录 + 旧版 2D 模板兼容 + 动态画布预览/缩放 + 规格与校验摘要 + 去建模·烘焙跳转；烘焙页高级参数/批量历史折叠（功能全保留）+ 384×576/512×768/自定义单格 + 图集预估与超限提前拒绝 + 完成后自动刷新汇总。
- v2.3.0（2026-12-20）：外部工具自动更新（清单 schema 2、检查更新、下载/校验/冒烟/备份/原子替换/回滚、真实联网自检、统一适配器契约与 5 个任务配方入口）；保持现有功能不精简，未做面板 UI 拆分。
- v2.2.1（2026-12-20）：ArtPack 统一目录（三子页共用一级/二级目录树、提示词归入目录、包移动、删除保护、持久化目录与旧库自动迁移）；只做统一目录，未精简资源槽/角色旧动作台/提示词编辑区/像素风/发布包。
- v2.2.0（2026-12-20）：BoneDry 真骨骼、真骨骼烘焙与 SpriteFrames 导出、参数/风格/8192 保护、批量队列、舞台模块库、资产历史回退、core 基础设施、工具自检、ArtPack 一二级目录、打包与文档。
- v2.1.0（2026-12-20）：Sculta 建模驱动、Hullyeah 碰撞壳、3D→2D 序列帧烘焙。
- 旧版沿革见 `CHANGELOG.md`。

