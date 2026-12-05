# 守桥人（Gunlord 汉化版）

> 本仓库为 [`solutionsunity/gunlord`](https://github.com/solutionsunity/gunlord)（Apache-2.0）的中文汉化分叉。
> 原作者版权与许可见 `LICENSE`、`NOTICE`、`CREDITS.md`；玩法、数值与原生模拟沿用上游，未做改动。
>
> 汉化范围：界面文案、关卡名、遗物 / 技能 / 武器名、加载页与结算文案；UI 字体替换为 Noto Sans CJK SC 子集。
> 内置更新检查已指向本仓库 Releases；安卓包名 `com.gongwenjia.gunlord`。

## 在线试玩

- **网页版（手机浏览器可玩）：** https://gongwenjia666.github.io/GAME_Gunlord/
- **安卓 APK：** 从最新 [Release](https://github.com/gongwenjia666/GAME_Gunlord/releases) 下载，或查看最新一次 [构建记录](https://github.com/gongwenjia666/GAME_Gunlord/actions/workflows/build.yml)。

每次推送到 `main` 都会重新构建并部署网页版；打上 `v*` 标签会发布 Release。GitHub Pages 只从 `main` 部署，所以发布标签时要把标签和 `main` 一起推送（`git push origin main vX.Y.Z`）；只推标签不会更新线上站点。

## 本地运行

需要 Godot 4.7。

首次运行先烘焙人群角色（生成产物，不入库）；缺少它时游戏仍可运行，角色以占位胶囊代替。

人群模拟与绘制在原生库 `native/`（C++，GDExtension，godot-cpp 10）中，首次导入前要先为本机平台编译。CI 会为 Linux、网页（Emscripten 4.0.20，对应 Godot 4.7 网页模板所用版本）和安卓（NDK 28.1.13356709）三端编译。每个平台要使用各自独立的 godot-cpp 检出：godot-cpp 生成的绑定目录布局按首个编译的平台确定，用其他平台布局编译出的库在 Godot 加载时会崩溃。

    git clone --branch 10.0.0-stable https://github.com/godotengine/godot-cpp godot-cpp-linux
    cd native && GODOT_CPP=../godot-cpp-linux scons platform=linux target=template_release api_version=4.7
    # 网页：  GODOT_CPP=../godot-cpp-web scons platform=web threads=no target=template_release api_version=4.7
    # 安卓：  GODOT_CPP=../godot-cpp-android scons platform=android arch=arm64 target=template_release api_version=4.7

    godot --headless --path . --import
    godot --headless --path . -s tools/bake_crowd.gd

| 任务 | 命令 |
|---|---|
| 编辑器内游玩 | 用 Godot 4.7 打开 `project.godot`，按 F5 |
| 平衡与漂移探测（手工关卡、抽样生成关卡） | `godot --headless --path . -s tests/simulate.gd`（加 `-- all` 检查全部生成关卡） |
| 交战探测（敌人阵亡位置、首领受击时长） | `godot --headless --path . -s tests/engagement.gd` |
| 每帧 CPU 耗时（模拟与视图） | `godot --headless --path . -s tests/frame_cost.gd` |
| 向 `assets/map/forged.json` 追加更多地图节点 | `godot --headless --path . -s tools/forge_map.gd -- 20` |
| 导出地图与生成首领战画面到 `build/` | `xvfb-run godot --path . --audio-driver Dummy --rendering-driver opengl3 --resolution 720x1280 --fixed-fps 60 -s tests/map.gd -- 10` |
| 渲染游戏图标、单位头像与主视觉到 `assets/art/`（已入库） | `xvfb-run godot --path . --audio-driver Dummy --rendering-driver opengl3 --resolution 1080x1920 -s tools/render_art.gd` |
| 地图输入：拖动滚动、点按进入、滚轮滚动 | `godot --headless --path . -s tests/map_input.gd` |
| 音量按钮：展开、底部静音、收起、不带动地图滚动 | `godot --headless --path . -s tests/volume_input.gd` |
| 烘焙人群角色到 `assets/baked/` | `godot --headless --path . -s tools/bake_crowd.gd` |
| 模型画廊到 `build/gallery.png` | `xvfb-run godot --path . --audio-driver Dummy --rendering-driver opengl3 --resolution 1280x720 -s tests/gallery.gd -- shoot 0.3` |
| 时刻 T 的小队特写到 `build/` | `xvfb-run godot --path . --audio-driver Dummy --rendering-driver opengl3 --resolution 720x1280 --fixed-fps 60 -s tests/closeup.gd -- T` |
| 菜单、各关卡战场与结算画面到 `build/` | `xvfb-run godot --path . --audio-driver Dummy --rendering-driver opengl3 --resolution 720x1280 --fixed-fps 60 -s tests/screens.gd` |
| 逐帧渲染到 `build/` | `xvfb-run godot --path . --audio-driver Dummy --rendering-driver opengl3 --resolution 720x1280 --fixed-fps 60 -s tests/screenshot.gd` |
| 网页构建 | `godot --headless --path . --export-release Web build/web/index.html`，然后托管 `build/web/` |

操作方式：手指或鼠标拖动，也可用方向键。

## 目录结构

- `src/content/`：数据 —— 武器、车道物件、关卡时间线
- `src/view/`：绘制与 HUD；只读模拟结果，不回写模拟。`View` 编排帧流程，`Stage` 是静态场景，`crowd.gdshader` 播放烘焙好的动画
- `native/`：原生库（C++）。确定性模拟（`Battle` 每 tick 驱动 `Squad`、`Lane`、`Shots`、`Arms`）；`Crowd` 一次批量绘制；`Painter` 每帧按模拟结果填充人群
- `tools/`：人群烘焙工具与内置武器模型
- `assets/third_party/`：CC0 与 OFL 素材包及其许可（见 CREDITS.md）；`assets/baked/`：烘焙产物
- `tests/`：无头机器人与帧渲染器

## 许可

代码与原始素材：[Apache License 2.0](LICENSE)，版权所有 2026 Solutions Unity。三方素材保留各自许可，见 [CREDITS.md](CREDITS.md) 与 [NOTICE](NOTICE)。

> 附：`DESIGN.md`、`RESEARCH.md` 为上游英文设计与调研笔记，供开发参考，未翻译。
