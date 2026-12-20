@tool
extends RefCounted
class_name CharacterStudioCtexWriter
## CharacterStudio v2.2 · 无编辑器导入环境下的无损纹理落盘器
## 背景：本工程 build/ 带 .gdignore（防止 2.9GB 构建产物被扫描），且 headless --import 在 C# 主工程上不可用；
##       插件运行时生成的 SpriteFrames(.tres) 若直接 ext_resource 指向裸 PNG，ResourceLoader.load 会报
##       “No loader found for resource ...png”。这里按 Godot 4.8 `CompressedTexture2D` 无损 ctex（GST2 v1 + WebP 无损）
##       格式写出 .godot/imported/<file>-<md5>.ctex 与 .png.import remap，使编辑器/headless 都能直接 load 刚烘焙的图集。
## 说明：这是对 Godot 公开导入产物格式的最小写入器（仅 lossless / 无 mipmap / 2D 画布纹理）；若在编辑器中重新导入，
##       Godot 会用默认 importer 覆盖出同样的结果，不影响使用。

const MAGIC_GST2 := 0x32545347       # little-endian bytes "GST2"
const HDR_SIZE := 56
const FLAGS_CONST := 0x0D000000      # bytes 00 00 00 0D（Godot 4.8 lossless WebP 纹理标记）
const HQ_QUALITY := 0.92


## 把一张 RGBA8 Image 写成 Godot 可 load 的 PNG 纹理：
##   - 原 PNG 仍正常保存到 <png_res_path>（给美术/外部工具看）
##   - 同步生成 .godot/imported/...ctex 与 <png_res_path>.import（让 ResourceLoader.load(png_res_path) 立即可用）
## 返回 {ok, ctex_res, ctex_abs, import_res, bytes, error}
static func write_lossless_png(img: Image, png_res_path: String) -> Dictionary:
	if img == null or img.is_empty():
		return {"ok": false, "error": "空图像"}
	var im := img
	if im.get_format() != Image.FORMAT_RGBA8:
		im = img.duplicate() as Image
		im.convert(Image.FORMAT_RGBA8)
	var w := im.get_width()
	var h := im.get_height()
	if w <= 0 or h <= 0 or w > 65535 or h > 65535:
		return {"ok": false, "error": "纹理尺寸超出 ctex 写入范围：%dx%d" % [w, h]}
	var webp: PackedByteArray = im.save_webp_to_buffer(true, HQ_QUALITY)
	if webp.is_empty():
		return {"ok": false, "error": "WebP 无损编码失败：%s" % png_res_path}
	var abs_png := ProjectSettings.globalize_path(png_res_path)
	DirAccess.make_dir_recursive_absolute(abs_png.get_base_dir())
	if im.save_png(abs_png) != OK:
		return {"ok": false, "error": "PNG 写盘失败：%s" % png_res_path}
	var out := PackedByteArray()
	out.resize(HDR_SIZE + webp.size())
	out.encode_u32(0, MAGIC_GST2)
	out.encode_u32(4, 1)                # version
	out.encode_u32(8, w)
	out.encode_u32(12, h)
	out.encode_u32(16, FLAGS_CONST)
	out.encode_u32(20, 0xFFFFFFFF)      # mipmap limit = -1
	for i in range(24, 36):
		out[i] = 0
	out.encode_u32(36, 2)
	out.encode_u16(40, w)
	out.encode_u16(42, h)
	out.encode_u32(44, 0)
	out.encode_u32(48, 5)
	out.encode_u32(52, webp.size())
	for i in range(webp.size()):
		out[HDR_SIZE + i] = webp[i]
	var ctex_name := "%s-%s.ctex" % [png_res_path.get_file(), png_res_path.md5_text()]
	var ctex_res := "res://.godot/imported/" + ctex_name
	var ctex_abs := ProjectSettings.globalize_path(ctex_res)
	DirAccess.make_dir_recursive_absolute(ctex_abs.get_base_dir())
	var f := FileAccess.open(ctex_abs, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "ctex 写入失败：%s" % ctex_res}
	f.store_buffer(out)
	f.close()
	var import_text := "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\npath=\"%s\"\nmetadata={\n\"vram_texture\": false\n}\n\n[deps]\n\nsource_file=\"%s\"\ndest_files=[\"%s\"]\n\n[params]\n\ncompress/mode=0\ncompress/high_quality=false\ncompress/high_quality_mode=0\ncompress/lossy_quality=0.7\ncompress/uastc_level=0\ncompress/rdo_quality_loss=0.0\ncompress/hdr_compression=1\ncompress/normal_map=0\ncompress/channel_pack=0\nmipmaps/generate=false\nmipmaps/limit=-1\nmipmaps/preserve_alpha_test_coverage=false\nmipmaps/alpha_test_threshold=0.5\nroughness/mode=0\nroughness/src_normal=\"\"\nprocess/channel_remap/red=0\nprocess/channel_remap/green=1\nprocess/channel_remap/blue=2\nprocess/channel_remap/alpha=3\nprocess/fix_alpha_border=false\nprocess/premult_alpha=false\nprocess/normal_map_invert_y=false\nprocess/hdr_as_srgb=false\nprocess/hdr_clamp_exposure=false\nprocess/size_limit=0\ndetect_3d/compress_to=1\n" % [ctex_res, png_res_path, ctex_res]
	var imp_abs := abs_png + ".import"
	var f2 := FileAccess.open(imp_abs, FileAccess.WRITE)
	if f2 == null:
		return {"ok": false, "error": "png.import 写入失败：%s" % imp_abs}
	f2.store_string(import_text)
	f2.close()
	return {"ok": true, "error": "", "ctex_res": ctex_res, "ctex_abs": ctex_abs, "import_res": png_res_path + ".import", "bytes": out.size()}