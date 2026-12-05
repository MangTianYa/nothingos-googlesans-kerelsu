# Nothing OS Google Sans (Flex) — KernelSU Module

专为 **Nothing OS（Android 15+）** 打造的 KernelSU 无系统修改字体模块：将系统默认无衬线字体替换为 **Google Sans Flex（可变字体）** 并搭配 **Google Sans** 西里尔/希腊字母回退，同时支持系统级**字体粗细调节**。

## 核心特性

- **原生 Google Sans 家族（SIL OFL 1.1 官方版本）**
  - 主字体采用 `GoogleSansFlex[ROND,opsz,slnt,wdth,wght].ttf`（v5.000），完整保留 `wght (1–1000)`、`wdth (25–151)`、`slnt (-10–0)`、`opsz (1–144)`、`ROND (0–100)` 全部可变轴。该字体**没有 `ital` 轴**，因此斜体通过独立的 `slnt=-10` font 条目实现。
  - 西里尔与希腊字母采用 `GoogleSans[GRAD,opsz,wght].ttf`（v14.000）作为首要回退，其 `wght` 范围为 **400–700**（更细的字重会钳制到 400）。
  - 最后一级安全回退使用 `Roboto[ital,wdth,wght].ttf`（v3.016，内部重命名为 `RobotoFB`），追加在所有 Noto / 语言回退族之后，避免组合变音符号（如 `U+0336` 删除线）等特殊符号缺字变豆腐块，同时不抢占 Noto 的各脚本字体。
- **支持系统调节粗细**
  - `font_fallback.xml` 为 `sans-serif`、`sans-serif-condensed`、`roboto`、`roboto-flex` 以及 Nothing OS 的 `inter` / `geist` / `google-sans` 等 UI 字体族开启 `supportedAxes="wght"`，并与 `sans-serif-thin/light/medium/black` 权重别名联动。
  - 系统开启“粗体文字”或调整 `font_weight_adjustment`（`-200 ~ +500`）时，`wght` 轴可连续插值，不会丢失 `Medium` 与 `Bold` 的对比度。
  - 系统“字体大小 / 显示大小”缩放只改变字号，**不会驱动 `opsz` 轴**；`opsz` 保留在字体中供应用自行调用。任意 `font_scale` 下都不会裁切字形。
- **深度适配 Nothing OS**
  - 刷入时在设备端通过 `customize.sh` + `patch_xml.awk` **动态修补本机真实存在的** `/system/etc/font_fallback.xml`、`/system/etc/fonts.xml`、`/system/etc/ntfonts.xml` 以及 `/product/etc/fonts_customization.xml`，而非硬编码覆盖其他 ROM 的 XML。
  - 修补后的 XML 会写入 `nothing-google-sans-module` 标记注释，重装时据此识别旧补丁，避免“XML 回退到原版但字体已被替换”的不一致状态。
  - 保留本机自带的 **NDot / NType / Lettera / GeistMono** 点阵与等宽字体、**中日韩 CJK 字体** 以及 **Emoji** 回退链；`RobotoSlab`、`GoogleSansCode`、`Math` 等非 UI 字体族同样不被替换。
  - 修复 Gecko/Firefox 内部字体名匹配问题（主字体内部族名映射为 `Roboto`，安全回退重命名为 `RobotoFB`）。

## 符号链接策略

模块**只**为“补丁后 XML 实际引用到的字体文件名”建立符号链接（主要是 OEM 的 `Geist-Regular.ttf`、`Inter-Regular.otf`、`GoogleSans-Regular.ttf` 等），指向 `Roboto-Regular.ttf`。

`Roboto-Bold.ttf`、`Roboto-MediumItalic.ttf`、`RobotoCondensed-*.ttf`、`DroidSans-Bold.ttf` 等**字重 / 斜体 / 压缩变体文件名不再被链接**，它们保持系统原版内容。这样直接按文件名读取字体的应用仍能拿到正确的字重与斜体，而不是全部塌缩成 400 正体。走 XML 的应用（绝大多数）则由 `wght` / `wdth` / `slnt` 轴获得正确的可变渲染。

## 安装说明

1. 使用提供的打包脚本生成可刷入 ZIP（或直接使用输出目录中的 `.zip`）。
2. **先**安装挂载元模块（如 `meta-overlayfs`）并重启，**再**安装本模块：模块内容只在安装那一刻写入元模块的 ext4 镜像，顺序颠倒、或安装后更换/重装元模块，都需要**重新安装本模块**，否则模块会显示已启用但静默不生效。
3. 打开 **KernelSU Manager** → **模块** → **从本地安装**。
4. 重启手机生效。
5. 安装后可在 **设置 → 显示 → 字体和显示大小** 调节字体大小与粗体文字；也可在 KernelSU 模块页点击 **执行（Action）** 查看诊断日志，开机诊断会自动写入模块目录下的 `service.log`。

> 注：KernelSU 默认走 `boot-completed.sh` 阶段，Magisk / APatch / 旧版 KSU 会自动回退到 `service.sh` 执行开机诊断（同一启动周期内互斥去重，不会重复记录）。

## 安装校验与设备防护

安装脚本会在写入目标系统 XML 前做严格校验，任一项不通过即中止或跳过该 XML：

- `patch_xml.awk` 自身校验输出文档的良构性（唯一且受支持的根标签、标签配对、至少一个 `family`），失败时退出码非 0 且**不输出任何内容**；
- 安装脚本另外检查 awk 退出码、模块标记、`GoogleSans-Regular` / `RobotoFB-Regular` 回退是否真的插入、标记是否唯一，以及输出是否与源文件不同（源文件已带本模块标记时允许相同，用于重装）；
- 全部通过后才 `mv` 到目标路径，避免写入损坏的 `font_fallback.xml` 导致 FontManager 异常。

设备防护：

- 非 Nothing 设备（按 `ro.product.brand` / `ro.product.manufacturer` / `ro.product.model` / `ro.nothing.version.id` / `ntfonts.xml` 综合判断）**默认中止安装**；
- KernelSU 环境下缺少 `/data/adb/metamodule` 时**默认中止安装**；
- 两种情况都可以用 `FORCE_INSTALL=1` 显式覆盖（自行承担风险）。

## 已知限制

- **OTA 之后必须重装本模块。** 模块保存的是安装那一刻的完整 XML 副本；系统升级后原版 XML 可能引用已删除或改名的字体。诊断日志会比对 `ro.build.fingerprint` 并在不一致时给出警告。
- **`ntfonts.xml` 的 schema 未经真机确认。** 本模块只支持 `<familyset>` 结构；如果它是 `<fonts-modification>`，补丁会被拒绝并在安装日志中明确报告，不会生成缺少 `customizationType` 的非法节点。此时 `persist.sys.ntfont=2` 仍使用系统原版 Nothing 字体。
- **legacy `fonts.xml` 不支持 `supportedAxes`。** 该 schema 没有可变轴声明，因此只读取 `fonts.xml` 的应用不会响应 `font_weight_adjustment`；Android 15+ 以 `font_fallback.xml` 为主，影响有限。
- `RobotoStatic-Regular.ttf` 是**模块新增的文件名**（尽管名字里有 Static，它其实是 Roboto 可变字体），并非 ROM 原生文件。它与补丁后的 XML 同属一个模块 overlay：应用开启 KernelSU `Umount modules` 时两者一起回退到系统原版，不会在 `minikin::Font::prepareFont` 崩溃。

## 开发

```sh
sh tests/run_tests.sh
```

回归测试使用真实的 AOSP 15 `font_fallback.xml` / `fonts.xml` 以及一份代表 Nothing OS 风格的 `fonts_customization.xml` 样本，覆盖三种模式的输出正确性、**幂等性**（同一 XML 连续跑两次输出必须完全一致）、属性保留、恶意/畸形输入拒绝、CDATA、属性值中的 `>`、CRLF 输入等。