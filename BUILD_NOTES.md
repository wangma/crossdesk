# CrossDesk 多平台构建说明（基线 + 平台分支架构）

## 仓库与分支模型

- 仓库：`git@github.com:wangma/crossdesk.git`（fork 自上游 `kunkundi/crossdesk`）
- 基线版本：**v1.7.9-1**（commit `a427a02`）
- 子模块：`deps/submodules/minirtc`（fork 到 `wangma/minirtc`，pin 到含构建适配的提交）

### 分支结构

```
baseline-v1.7.9-1   ← 官方 v1.7.9-1 原样（固定基线，只读，不直接编译）
        │
        ├── win-amd64    ← baseline + Windows 构建适配 + wm- 前缀 + build_win.bat
        ├── linux-arm64  ← baseline + build_linux.sh
        └── android      ← baseline + build_android.sh
```

**设计目标**
1. **基线可升级**：新版本做成 `baseline-vX.Y.Z`，各平台分支 `rebase`/`merge` 过去即可。
2. **换机器即编**：`git clone -b <平台分支>` → 跑对应构建脚本 → 完成。
3. **不依赖远程主线**：所有代码（含基线、minirtc）都在自己的仓库里。
4. **同机切换**：`git checkout win-amd64 / linux-arm64 / android`，产物按平台分目录互不覆盖。

> 切换分支前先 `git stash` 或提交；切换后执行 `git submodule update --init --recursive` 同步子模块。

---

## 首次克隆（任意平台）

```bash
git clone -b win-amd64   git@github.com:wangma/crossdesk.git   # Windows
git clone -b linux-arm64 git@github.com:wangma/crossdesk.git   # Linux
git clone -b android     git@github.com:wangma/crossdesk.git   # Android

cd crossdesk
git submodule update --init --recursive
```

---

## Windows x64（分支 `win-amd64`）

**环境**
- Visual Studio 2022 Community（MSVC x64）
- xmake >= 3.1.1
- CMake 3.29.6 + ninja 1.12.1（脚本内 `TOOLS_DIR` 可覆盖，或放 PATH）

**构建**
```bat
build_win.bat          :: 配置 + 编译
build_win.bat build    :: 仅编译（复用配置）
build_win.bat clean    :: 清理后重编
```

**产物**：`build\windows\x64\release\wm-crossdesk.exe`

**关键适配**
- `xmake.lua`：Windows 下禁用 ninja cmake 生成器（避免 rules.ninja 报错）
- minirtc：libopus/libyuv/openfec 的 xmake.lua 适配（已 pin 到 fork 提交）

---

## Ubuntu / Linux（分支 `linux-arm64`）

> ⚠️ **未验证初稿**：`build_linux.sh` 尚未在真实 Linux/arm64 硬件上实测，
> 依据官方 CI 编写，可能需要修正。请在 OrangePi 5 Plus 上验证，编通后把
> 修正提交回 `linux-arm64` 分支。

**环境准备（一次）**
```bash
# xmake >= 3.1.1
curl -fsSL https://xmake.io/shget.text | bash
source ~/.xmake/profile

# apt 构建依赖
chmod +x build_linux.sh
./build_linux.sh deps

# CUDA（USE_CUDA=true 时需要，官方用 CUDA 12.6）
```

**构建**
```bash
./build_linux.sh              # 配置 + 编译（默认 USE_CUDA=true USE_WAYLAND=true）
./build_linux.sh build        # 仅编译
./build_linux.sh clean        # 清理后重编
USE_CUDA=false ./build_linux.sh   # 无 CUDA 机器
```

**产物**：`build/linux/<arch>/release/crossdesk`
- arm64 原生 → `build/linux/arm64/release/crossdesk`
- x86_64 → `build/linux/x86_64/release/crossdesk`

**说明**
- 官方 CI 在 `ubuntu-24.04-arm` 原生 arm64 上构建，用 gcc-10。
- 脚本优先用 `gcc-10/g++-10`，没有则回退默认 `gcc/g++`。
- 在 x86_64 上出 arm64 产物需交叉编译工具链，工作量大，建议直接用 arm64 机器。

---

## Android（分支 `android`）

> ⚠️ **未验证初稿**：`build_android.sh` 尚未在真实环境实测，依据官方 CI
> 编写，可能需要修正。请在编译机上验证，编通后把修正提交回 `android` 分支。

**环境**
- Android SDK：`platform-tools`、`platforms;android-36.1`、`build-tools;36.0.0`、`ndk;28.2.13676358`
- JDK 17
- xmake >= 3.1.1

**构建**
```bash
export ANDROID_HOME=/path/to/android-sdk
./build_android.sh            # debug + release
./build_android.sh debug      # 仅 debug
./build_android.sh release    # 仅 release（未签名）
./build_android.sh clean      # 清理后重编
./build_android.sh sdk        # 打印所需 SDK/NDK 版本
```

**产物**：`apps/android/app/build/outputs/apk/{debug,release}/`

---

## 升级基线流程

```bash
# 1. 拉取上游新版本，建新基线分支
git fetch upstream
git checkout -b baseline-v1.8.0 upstream/<tag-or-commit>

# 2. 各平台分支 rebase 到新基线
git checkout win-amd64
git rebase baseline-v1.8.0      # 解决冲突（通常仅 xmake.lua / 构建脚本）

git checkout linux-arm64
git rebase baseline-v1.8.0

git checkout android
git rebase baseline-v1.8.0

# 3. 推送
git push origin baseline-v1.8.0 win-amd64 linux-arm64 android
```

---

## 目录约定（源码与构建环境分离）

```
<任意路径>\
├─ crossdesk\            # 源码（git 仓库，跨平台共享）
├─ _tools\               # Windows 工具链（cmake329 / ninja，可选）
├─ _pkgcache\            # xmake 包缓存（Windows，可选）
└─ BUILD_NOTES.md        # 本文件
```

构建脚本均**自定位**（以脚本所在目录为源码根），clone 到任何路径都能直接运行。
