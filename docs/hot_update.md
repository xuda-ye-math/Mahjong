# 游戏内热更新指南（Hot-Patch & Release Workflow）

霓虹雀庄内置了基于 Godot `ProjectSettings.load_resource_pack(..., true)` 的差量热更新系统（`src/autoload/updater.gd`），玩家可在 **设置 → 版本** 中点击「检查更新」与「更新」，无需重装整个 `.exe` 即可获取修复与资源更新。

---

## 工作原理

1. **首序启动挂载**：`Updater` 在 `project.godot` `[autoload]` 中排在第一位，不依赖其他 autoload 或 `class_name` 脚本。游戏启动执行 `Updater._init()` 时（早于 `I18n`、`Settings` 及场景加载），会检查 `user://updates/state.json`。
2. **兼容性与崩溃回滚保护**：
   - 仅当补丁的 `base` 与当前安装包基础版本（`res://data/version.json`）一致、`engine` 与当前 Godot `X.Y.Z` 版本一致、补丁版本号高于基础版本、且 `boot_attempts < 3` 时才挂载 `.pck`。
   - 挂载前自增 `boot_attempts`；主界面成功进入 `_ready()` 后调用 `Updater.mark_boot_ok()` 将计数清零。若补丁导致启动连续失败 3 次，下次启动会自动清理 `state.json` 并回退到原版基础包。
   - 若用户安装了更新后的完整版 `.exe`（基础版本变化），旧补丁与过期 `.pck` / `.part` 会在启动前自动清理。
3. **检查与校验**：
   - 点击「检查更新」请求 `https://github.com/xuda-ye-math/Mahjong/releases/latest/download/update.json`。
   - 若命中兼容热补丁，下载 `.pck.part`，校验文件字节长度与 **SHA-256**，通过后原子重命名并写入 `state.json`，点击「立即重启」生效；若跨基础版本/引擎版本，则按钮提示「下载完整版」并跳转 GitHub Release 页面。

---

## 发布流程（Windows / PowerShell）

### 1. 发布完整版本（例如 `v0.3.6`）

完整版本除了导出 `.exe`，还需导出并妥善保存 `base_<ver>.pck`，供后续版本制作差量补丁：

```powershell
$godot = Join-Path (Split-Path (Get-Command Godot.exe).Source) "Godot_console.exe"
& $godot --headless --path . --export-release "Windows Desktop" dist/NeonMahjongParlor.exe
& $godot --headless --path . --export-pack "Windows Desktop" dist/base_0.3.6.pck
py tools/make_update_manifest.py --version 0.3.6 --out dist/update.json --notes-zh "修复对局体验并加入热更新" --notes-en "Match fixes and hot-update support"
```

- 上传至 GitHub Release（Tag `v0.3.6`，勾选 **Set as the latest release**）：
  - `NeonMahjongParlor.exe`
  - `update.json`
- 本地或 CI **留存** `dist/base_0.3.6.pck`（无需公开给玩家，但制作 `0.3.7` 补丁时必用）。

### 2. 发布热更新补丁（例如 `v0.3.7`）

1. 修改代码/场景/资源，并将 [data/version.json](file:///c:/Users/21849/Desktop/Mahjong/data/version.json) 与 [project.godot](file:///c:/Users/21849/Desktop/Mahjong/project.godot) 的版本号改为 `0.3.7`。
2. 导出差量 `.pck` 并生成带 `sha256` 的 `update.json`：

```powershell
$godot = Join-Path (Split-Path (Get-Command Godot.exe).Source) "Godot_console.exe"
& $godot --headless --path . --export-patch "Windows Desktop" dist/patch_0.3.7.pck --patches dist/base_0.3.6.pck
py tools/make_update_manifest.py --version 0.3.7 --patch dist/patch_0.3.7.pck --base-versions 0.3.6 --engine 4.7.2 --out dist/update.json --notes-zh "修复若干对局 bug" --notes-en "Fix match edge cases"
```

3. 上传至新 GitHub Release（Tag `v0.3.7`，勾选 **Set as the latest release**）：
   - `patch_0.3.7.pck`
   - `update.json`
   - （建议一并上传新完整包 `NeonMahjongParlor.exe` 并留存 `dist/base_0.3.7.pck`，以便新用户直接下载最新完整版、后续补丁可同时覆盖多个 `base_versions`）。

---

## 环境变量调试覆盖

- `NMP_UPDATE_DIR`：覆盖更新目录（默认 `user://updates`）。
- `NMP_UPDATE_MANIFEST_URL`：覆盖 `update.json` 地址（默认 GitHub `releases/latest/download/update.json`）。

---

## 已知边界限制

- **不可热更的部分**：`src/autoload/updater.gd` 自身与 `project.godot` 在挂载补丁前已被引擎读取，修改这两者需要发布完整版安装包。
- **新增 `class_name` 全局类**：Godot 在启动早于 autoload 的阶段加载全局类缓存（`.godot/global_script_class_cache.cfg`），因此**新增**带 `class_name` 的脚本需要完整版更新；修改现有脚本、场景、贴图、音频或 JSON 配置均可直接热更生效。
- **仅包含资源/脚本**：Godot 引擎大版本升级或原生扩展变更不支持差量包，系统会自动引导玩家打开「下载完整版」。
