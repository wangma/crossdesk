# CrossDesk 三端同步指南（Windows / Ubuntu / Android）

> 本文档说明：我们做了什么、基线是什么、GitHub 上的当前状态、以及 Ubuntu/Android 端编译通过后如何与 Windows 端统一。
> 目的：让三台机器（Windows 开发机、OrangePi 5 Plus、Android 编译机）基于同一套仓库和分支模型协作，互不冲突。

---

## 一、我们做了什么（总览）

把上游 `kunkundi/crossdesk` fork 到自己的仓库 `wangma/crossdesk`，并采用 **"基线 + 平台分支"** 架构：

- **一个固定基线分支**：保存官方原版代码，作为所有平台分支的共同祖先。
- **每个平台一个分支**：在基线之上叠加该平台的构建适配（脚本、xmake 调整等）。
- **子模块自包含**：`minirtc` 也 fork 到 `wangma/minirtc`，并 pin 到含构建适配的提交，不再依赖上游。

这样做的收益：
1. 基线可升级：上游出新版本，只需新建基线分支，各平台分支 rebase 过去。
2. 换机器即编：`git clone -b <平台分支>` + 跑脚本即可。
3. 不依赖远程主线：代码 + minirtc 全在自己仓库。
4. 同机切换：`git checkout` 切分支，产物按平台分目录隔离。

---

## 二、基线是什么

| 项目 | 值 |
|---|---|
| 上游仓库 | `kunkundi/crossdesk` |
| 基线版本 | **v1.7.9-1** |
| 基线分支 | `baseline-v1.7.9-1` |
| 基线 commit | `5adbaa1`（在官方 `a427a02` 之上仅改 `.gitmodules` 指向 fork） |
| 子模块 | `deps/submodules/minirtc` → `wangma/minirtc`，pin 到 `4ae085a` |

> 基线分支**只读、不直接编译**。它只做两件事：保存官方原样代码 + 把子模块 URL 指向自己的 fork。

---

## 三、GitHub 上的当前状态

仓库：`git@github.com:wangma/crossdesk.git`

| 分支 | 远程 commit | 内容 | 编译状态 |
|---|---|---|---|
| `baseline-v1.7.9-1` | `5adbaa1` | 官方 v1.7.9-1 原样 + .gitmodules 指向 fork | 不直接编译（基线） |
| `win-amd64` | `28d9e0d` | 基线 + Windows 适配 + `wm-` 前缀 + `build_win.bat` | ✅ **已实测可编译** |
| `linux-arm64` | `bfb96b2` | 基线 + `build_linux.sh`（标注未验证初稿） | ⏳ 待 OrangePi 验证 |
| `android` | `bb2a6eb` | 基线 + `build_android.sh`（标注未验证初稿） | ⏳ 待编译机验证 |

子模块仓库：`git@github.com:wangma/minirtc.git`
- 分支 `wm-build`，含构建适配提交 `4ae085a`（libopus / libyuv / openfec 的 xmake 适配）。
- 四个分支的 `.gitmodules` 均指向该 fork，子模块 pin 到 `4ae085a`。

> 说明：`baseline`、`dev` 是 fork 时带过来的上游分支，可忽略，不参与我们的三端协作。

---

## 四、各端如何拉取与编译

### Windows（分支 `win-amd64`，已实测）
```bat
git clone -b win-amd64 git@github.com:wangma/crossdesk.git
cd crossdesk
git submodule update --init --recursive
build_win.bat
```
产物：`build\windows\x64\release\wm-crossdesk.exe`

### Ubuntu / OrangePi（分支 `linux-arm64`，待验证）
```bash
git clone -b linux-arm64 git@github.com:wangma/crossdesk.git
cd crossdesk
git submodule update --init --recursive
chmod +x build_linux.sh
./build_linux.sh deps      # 首次装依赖
./build_linux.sh           # 配置 + 编译
```
产物：`build/linux/<arch>/release/crossdesk`

### Android（分支 `android`，待验证）
```bash
git clone -b android git@github.com:wangma/crossdesk.git
cd crossdesk
git submodule update --init --recursive
export ANDROID_HOME=/path/to/android-sdk
./build_android.sh
```
产物：`apps/android/app/build/outputs/apk/{debug,release}/`

---

## 五、Ubuntu / Android 编完之后要做什么（重点）

> 这两个分支的脚本是**依据官方 CI 编写的初稿，未在真实硬件实测**。编通后需要把"实际能用的改动"回写到分支，让分支从"未验证初稿"升级为"实测可编译"。

### 步骤 1：在目标机器上编译
- 先按 `BUILD_NOTES.md` 里的**官方 CI 流程手动编一遍**（不要一上来就硬跑脚本）。
- 记录你**实际执行的命令**、安装的依赖、遇到的报错和解决办法。

### 步骤 2：把改动回写到分支
编译过程中如果改了任何东西（脚本、`xmake.lua`、依赖列表、环境变量等），都要提交回对应分支：

```bash
# 在 OrangePi 上（linux-arm64 分支）
git add -A
git commit -m "build(linux): fix build_linux.sh after real-hardware validation"
git push origin linux-arm64

# 在 Android 编译机上（android 分支）
git add -A
git commit -m "build(android): fix build_android.sh after real-hardware validation"
git push origin android
```

### 步骤 3：把"实际用的命令"反馈给 Windows 端
- 把最终跑通的命令、依赖清单、脚本 diff 发给 Windows 端（或直接 push，让 Windows 端 `git pull`）。
- Windows 端据此把 `build_linux.sh` / `build_android.sh` 的"未验证初稿"警告去掉，改成"实测版"。

### 步骤 4：验证脚本可复现
- 在目标机器上**删掉 build 目录、重新 clone 一次**，用最终脚本再编一遍，确认能复现。
- 复现成功后，该分支即视为"实测可编译"。

---

## 六、三端如何统一（协作约定）

### 1. 分支即平台，互不干扰
- Windows 只动 `win-amd64`，Ubuntu 只动 `linux-arm64`，Android 只动 `android`。
- 各平台分支的改动**只影响自己**，不会互相覆盖。

### 2. 公共改动走基线
- 如果某个改动是**三端都需要**的（比如升级上游版本、修公共 bug），应改在**基线**上，再让各平台分支 rebase。
- 平台专属改动（构建脚本、平台宏）留在各自分支。

### 3. 升级基线流程
```bash
# 1. 拉上游新版本，建新基线
git fetch upstream
git checkout -b baseline-v1.8.0 upstream/<tag-or-commit>

# 2. 各平台分支 rebase 到新基线
git checkout win-amd64   && git rebase baseline-v1.8.0
git checkout linux-arm64 && git rebase baseline-v1.8.0
git checkout android     && git rebase baseline-v1.8.0

# 3. 推送
git push origin baseline-v1.8.0 win-amd64 linux-arm64 android
```

### 4. 子模块同步
- 切换分支后务必执行：`git submodule update --init --recursive`
- 若 minirtc 有更新，先在 `wangma/minirtc` 推新提交，再在各平台分支 `git add deps/submodules/minirtc` 更新 pin。

### 5. 冲突处理原则
- rebase 冲突通常只出现在 `xmake.lua` 和构建脚本。
- 平台专属文件（`build_win.bat` / `build_linux.sh` / `build_android.sh`）冲突时，**保留各平台自己的版本**。
- 公共文件（`xmake.lua`）冲突时，以基线为准，再叠加各平台的条件判断。

---

## 七、当前待办清单

- [x] fork crossdesk 到 `wangma/crossdesk`
- [x] fork minirtc 到 `wangma/minirtc`，pin 构建适配提交 `4ae085a`
- [x] 建基线分支 `baseline-v1.7.9-1`
- [x] 建 `win-amd64` 分支并实测编译通过
- [x] 建 `linux-arm64` / `android` 分支（脚本标注未验证初稿）
- [x] 三端 clone + 子模块拉取验证通过
- [ ] **OrangePi 上验证 `build_linux.sh`，回写修正**
- [ ] **Android 编译机上验证 `build_android.sh`，回写修正**
- [ ] 两端编通后，去掉"未验证初稿"警告，标记为实测版

---

## 八、关键文件索引

| 文件 | 作用 | 所在分支 |
|---|---|---|
| `.gitmodules` | 子模块指向 `wangma/minirtc` | 全部分支 |
| `build_win.bat` | Windows 构建脚本 | `win-amd64` |
| `build_linux.sh` | Linux 构建脚本（未验证初稿） | `linux-arm64` |
| `build_android.sh` | Android 构建脚本（未验证初稿） | `android` |
| `BUILD_NOTES.md` | 各平台详细构建说明 | 全部分支 |
| `SYNC_GUIDE.md` | 本文件，三端同步指南 | 全部分支（建议） |
