# Plain Craft Launcher (PCL) 下载功能修复 + minecraft2shell 安全修复版（第三方修改，非官方）

> 基于官方 **2.99.0.0 (413)** 与 **2.99.0.1 (415)** 生成，修复版统一版本号 **2.99.0.2**。
>
> - 本项目为非官方第三方修改，与 PCL 作者及官方无关；PCL 版权归原作者所有。
> - 作者：龙腾猫跃（LTCat）｜ 官方仓库：<https://github.com/Meloong-Git/PCL> ｜ 官方下载：<https://meloong.com/pcl> ｜ 赞助作者：<https://meloong.com/afd/a/LTCat>
> - 本修复由 **DeepSeek** 分析并生成补丁。

## 问题现象

- 官方 2.99.0.0 (413) 起关闭 MC 下载功能，点击下载会报：
  > 为遵守相关法律法规，PCL 不再提供 MC 下载功能，非常抱歉 qwq……
- 官方 2.99.0.1 (415) 更新日志写着“删除：MC 下载功能相关入口”，实际上把入口整个删除/隐藏了：
  - 下载页左侧没有「原版游戏」；
  - 启动页在未安装游戏时不显示「下载游戏」按钮；
  - 版本选择页空列表时没有下载入口；
  - 「安装已有整合包」被隐藏；
  - 整合包安装逻辑被替换为直接抛异常。

这些功能在旧版本（如 2.13.1.1）里都是正常存在的。本项目只是把被删除/替换的实现恢复回来，不修改其它任何功能。

## 修复内容

| 版本（显示版本 2.99.0.2） | 基线 | 恢复/修复内容 |
|---|---|---|
| 415 线 | 官方 2.99.0.1 (415) | 下载页「原版游戏」入口与版本列表、启动页「下载游戏」按钮、版本选择页空列表「下载游戏」按钮、页面内「安装已有整合包」按钮；整合包安装分发（CurseForge / HMCL / MMC / MCBBS / Modrinth / 压缩包） |
| 413 线 | 官方 2.99.0.0 (413) | 下载页「原版游戏」版本列表；整合包安装分发与「安装已有整合包」 |
| 两个版本 | — | 安全修复（补丁 I）：把 `lwjgl-freetype` 3.4.1 / 3.4.3 替换为 Mojang 修补版（FreeType 2.15.0），防御 minecraft2shell 高危漏洞 |
| 两个版本 | — | 显示版本（补丁 J）：关于页/日志统一显示 2.99.0.2；程序集版本与 VersionCode（415 / 413）保持官方原值 |

修复后图标、界面、正版购买劝导逻辑、主色调均保持官方原样；安全修复只改变启动时传给游戏的库清单，不修改游戏本体。

## 版本号说明

- 本项目按“一轮修复 = 一个版本号”的方式发布：本轮「下载功能恢复 + minecraft2shell 安全修复」统一记为 **2.99.0.2**，不再使用 `v2.99.0.x-fixN` 这类按官方基线拆分的标签。
- 程序内部显示的版本名（关于页、日志、User-Agent 等）由补丁 J 统一改为 2.99.0.2；`AssemblyVersion` 与 `VersionCode`（413 / 415）保持不变。
- 为什么保留程序集版本与 VersionCode：
  - PCL 2.99.0.x 开源版本的更新检查是空实现（`ModSecret.UpdateCheckByButton` 只提示“该版本中不包含更新功能”），改显示版本名不会触发任何更新检测；
  - 但 WPF 资源与部分版本判断仍依赖程序集版本 / `VersionCode`，保持官方原值可避免兼容问题。
- 官方最新版仍是 2.99.0.1（413 / 415 是官方内部构建号）；**2.99.0.2 是本项目修复版的编号，不是官方版本**。

## 安全修复：minecraft2shell 高危漏洞

2026-11 公开的 [minecraft2shell](https://github.com/bikini/minecraft2shell) 漏洞：Minecraft Java 版客户端通过 `lwjgl-freetype` 内置的 FreeType 2.14.3 处理字体，
恶意服务器在资源包中投放特制 TrueType 字体即可触发字形 hinting 的越界写，最终在玩家电脑上执行任意代码（普通服务器即可投递，无需玩家额外确认）。

- 受影响：使用 `org.lwjgl:lwjgl-freetype` **3.4.1 / 3.4.3** 的 26.1 / 26.2 / 26.3；
- Mojang 修复：用 FreeType 2.15.0 重新构建并发布到 `libraries.minecraft.net`（版本号带 `-mojang-2.15.0` 后缀）；
- 问题：本地已安装的旧版本 JSON 不会自动更新，启动器需要主动替换库清单。

本项目与 [HMCL 3.17.3](https://github.com/HMCL-dev/HMCL)（`natives.json` 替换）及官方启动器的做法一致：补丁 I 在 `PCL.ModMinecraft.McLibListGetWithJson`
返回库清单前，把 `org.lwjgl:lwjgl-freetype:3.4.1` / `:3.4.3` 及 `natives-windows` / `-x86` / `-arm64` 变体替换为修补版工件名、下载地址、SHA1 与大小。
PCL 启动时的「补全文件」会自动下载并校验修补库（每个文件约 0.5~1.2 MB）。

说明：

- 只改启动时传给游戏的库清单，不修改游戏本体和已有文件；旧 26.x 实例首次启动会自动下载修补库。
- 已含 `-mojang-` 修补名的版本 JSON 不会被重复替换（幂等）。
- 与 HMCL 3.17.3 相同，1.20.5 ~ 1.21.11 使用的 `lwjgl-freetype` 3.3.3 不在替换范围内。
- 第三方启动器修复公告：<https://www.bilibili.com/opus/1275388180659437592>；详细补丁原理见 [docs/修复原理.md](docs/修复原理.md)。

## 下载与使用

在 **Releases** 中下载（`PCL2-DownloadFix-2.99.0.2.zip` / `PCL2-DownloadFix-2.99.0.2-413.zip`），解压后双击 `Plain Craft Launcher 2.exe`。
压缩包不包含账号、日志、个人设置或本机路径；首次运行会自动生成 PCL 设置。

**该下哪个？**

- 不确定就选 **`PCL2-DownloadFix-2.99.0.2.zip`（415 线）**：官方基线最新，恢复的下载与整合包安装入口最全。
- 只有一直固定在官方 **2.99.0.0 (413)**（例如因存档或配置原因不想升级）的用户，才选 **`PCL2-DownloadFix-2.99.0.2-413.zip`**。
- 两条线的 minecraft2shell 安全修复完全一致，区别只在官方基线与恢复的界面入口多少。
- 从旧修复版（`fix1` / 之前的 2.99.0.0、2.99.0.1 修复版）升级：直接用新 exe 覆盖旧的即可，配置、游戏文件夹与存档都不受影响。

> Release 标签：本轮只有一个 `v2.99.0.2`（两个压缩包）。旧的 `v2.99.0.0-fix1` / `v2.99.0.1-fix1` 仅含下载功能修复，已归档说明，仍可下载。

## 自行修补（推荐给注重安全的用户）

不直接使用别人给的 exe，也可以用官方原版自己生成（脚本自动识别版本，仅支持官方原版 413 / 415）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\patcher\apply_patch.ps1 -InputExe "官方原版PCL.exe" -OutputExe "PCL修复版.exe"
```

或把官方原版 exe 直接拖到 `patcher\apply_patch.bat` 上。脚本会先校验 SHA256，输出与本仓库 Release 中的 exe 完全一致（含补丁 J 的显示版本号）。

## 校验值

| 文件 | SHA256 |
|---|---|
| 官方 2.99.0.0 (413) | `6B6E1260CB5A1D6A303855F1C60CAB3D0BC1AEBBA7E40A964180188B271E7386` |
| 官方 2.99.0.1 (415) | `0DB34E19D9EEB6D496D20FABE786EC16BBD36BA6B0CCDC8D29CB7E909C114397` |
| 修复版 exe（415 线，显示 2.99.0.2） | `E9776A387B589BD02BAD0D0C062C25929C5E596B31169BB785D24055CA15D06E` |
| 修复版 exe（413 线，显示 2.99.0.2） | `3E5535B6A8E01FBC22B5946E0722D8D5B69E6F43286A5F03AD094916A565D59A` |
| Release 压缩包 | 见 [SHA256SUMS.txt](SHA256SUMS.txt) |

## 许可与声明

- PCL 的版权归原作者（龙腾猫跃 / 成都瓜皮龙科技有限公司）所有，本项目**不主张任何权利**。
- 本项目属于第三方修改（“重度使用”），按《PCL 存储库合理使用指南》要求：明确标注非官方、保留作者署名与赞助链接、公开修改内容与可复现补丁、未修改正版购买劝导逻辑、主色仍为蓝色。
- 相关文件：<https://github.com/Meloong-Git/PCL/blob/main/LICENCE>
- 本项目仅供学习交流与个人使用，请勿用于商业用途。
- 如原作者认为本项目不妥，请在本仓库提 Issue，我会立即删除。

## 致谢

- [龙腾猫跃 / Meloong-Git](https://github.com/Meloong-Git) —— PCL（Plain Craft Launcher）作者
- [Mono.Cecil](https://github.com/jbevain/cecil)（MIT License）
