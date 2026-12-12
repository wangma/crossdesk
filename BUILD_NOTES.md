# CrossDesk 多平台构建说明（v1.7.10 发布线）

本仓库是上游 `kunkundi/crossdesk` 的 fork，采用 **"基线 + 平台分支"** 架构，
所有构建所需源码（含 `minirtc` 子模块）都在 `wangma` 名下，**构建过程不访问上游仓库**。

---

## 1. 分支模型

```
baseline-v1.7.10      ← 上游 tag v1.7.10 原样 + .gitmodules 指向 fork + 产物忽略规则
        │
        ├── linux-arm64-v1.7.10  ← 基线 + build_linux.sh（本分支，已实测）
        ├── android-v1.7.10      ← 基线 + build_android.sh（已实测）
        └── win-amd64            ← 仍是 v1.7.9-1 基线，待跟进到 v1.7.10
```

| 分支 | 基线之上新增 |
|---|---|
| `baseline-v1.7.10` | `.gitmodules`（minirtc → `wangma/minirtc`）、`.gitignore`（忽略 `*.deb/*.apk/*.aab`） |
| `linux-arm64-v1.7.10` | `build_linux.sh`、`BUILD_NOTES.md`、`SYNC_GUIDE.md`、子模块 pin |
| `android-v1.7.10` | `build_android.sh`、`BUILD_NOTES.md`、`SYNC_GUIDE.md`、子模块 pin |

---

## 2. 基线

| 项目 | 值 |
|---|---|
| 上游仓库 | `kunkundi/crossdesk` |
| 基线版本 | **v1.7.10** |
| 上游 tag commit | `78ce34a` |
| 基线分支 | `baseline-v1.7.10` |
| 基线 commit | `564ff86`（`78ce34a` + `.gitmodules` 指向 fork + `.gitignore`） |
| 子模块 | `deps/submodules/minirtc` → `wangma/minirtc` |
| 子模块 pin | `2ded888`（`wm-build-v1.7.10`：`19446f0` + glib 修复 + Windows 适配） |

> 基线分支**不直接编译**，只承载官方代码；平台适配都在平台分支上。

---

## 3. 相对上游的修改清单

### 3.1 crossdesk 仓库

| 文件 | 改动 | 原因 |
|---|---|---|
| `.gitmodules` | `kunkundi/minirtc` → `wangma/minirtc` | 构建不依赖上游 |
| `.gitignore` | 新增 `*.apk`、`*.aab`、`*.deb`、`*.rpm`、`/dist/` | 产物只作为 release asset，禁止提交进 Git |
| `build_linux.sh` | 新增 | 一键构建 + 打包 deb |
| `build_android.sh` | 新增（android 分支） | 一键构建 native + APK |
| `BUILD_NOTES.md` / `SYNC_GUIDE.md` | 新增 | 构建说明与协作约定 |

### 3.2 minirtc 仓库（`wangma/minirtc`，分支 `wm-build-v1.7.10`）

| 提交 | 改动 | 原因 |
|---|---|---|
| `4988cf6` | `thirdparty/glib/xmake.lua`：android/harmony 下加 `-Dlibelf=disabled` | Android sysroot 没有 libelf，否则 meson 会拾取宿主 libelf 后编译 `gresource-tool.c` 失败 |
| `2ded888` | `thirdparty/{libopus,libyuv,openfec}/xmake.lua` | Windows 本地构建适配（LNK1000 / cmake 链接探测） |

子模块 pin 是 `2ded888`（`4988cf6` + Windows 适配）。三处 Windows 改动只影响 Windows 主机的 thirdparty 构建（CMake `try_compile` 探测、libyuv 头文件安装兜底、去掉链接型 `on_test`），Linux/Android 编译行为与 `4988cf6` 相同。

---

## 4. Linux / Ubuntu arm64（本分支，已实测）

**实测环境**：OrangePi 5 Plus（RK3588，Ubuntu 24.04，aarch64，系统 GCC 13，
CMake 3.28，Ninja 1.11，xmake 3.1.3）

**安装依赖（一次）**
```bash
chmod +x build_linux.sh
./build_linux.sh deps
```

**构建**
```bash
./build_linux.sh              # 配置 + 编译 + 打包两个 deb（默认）
./build_linux.sh build        # 仅编译（复用已有配置）
./build_linux.sh deb          # 从已有 release 二进制打包 deb
./build_linux.sh clean        # 清理后重新编译打包
CROSSDESK_VERSION=1.7.10 USE_WAYLAND=true ./build_linux.sh
DRY_RUN=1 ./build_linux.sh    # 只打印将执行的命令
```

**默认配置**（与已发布产物一致）
```
CROSSDESK_VERSION=1.7.10  USE_WAYLAND=true  USE_CUDA=false  USE_DRM=false
编译器：系统默认 GCC（未强制 gcc-10）
```

**产物**
```
build/linux/arm64/release/crossdesk
crossdesk-linux-arm64-1.7.10.deb                       （无桌面依赖）
crossdesk-virtual-desktop-xfce-linux-arm64-1.7.10.deb  （含 xvfb + xfce4 + dbus）
```

**校验**
```bash
dpkg-deb --info crossdesk-linux-arm64-1.7.10.deb | grep -E 'Package|Version|Architecture'
dpkg-deb --contents crossdesk-linux-arm64-1.7.10.deb | head
sha256sum *.deb
sudo apt-get install --simulate ./crossdesk-linux-arm64-1.7.10.deb
```

**运行**
```bash
sudo dpkg -i crossdesk-linux-arm64-1.7.10.deb      # 或 apt install ./crossdesk-...deb
crossdesk                                          # 启动器会设置 LD_LIBRARY_PATH
```
deb 内私有库在 `/usr/lib/crossdesk`（`libslint_cpp.so` 等），因此**在宿主上直接
`ldd build/.../crossdesk` 报 `libslint_cpp.so not found` 属正常**，以启动器运行才有效。

---

## 5. Android arm64（分支 `android-v1.7.10`，已实测）

Android 的详细步骤见 `android-v1.7.10` 分支的 `BUILD_NOTES.md`。要点：

- NDK `28.2.13676358`、JDK 17、xmake ≥ 3.1.1、SDK `build-tools;36.0.0`
- 先 `python3 -B apps/android/scripts/build_native.py`，再
  `./gradlew -PcrossdeskVersionName=1.7.10 -PcrossdeskVersionCode=9 :app:assembleDebug :app:assembleRelease`
- **aarch64 主机**需要 box64 包一层 x86_64 的 `aapt2`（构建工具链本身只有 x86_64 版），
  具体做法见该分支 `BUILD_NOTES.md` 的「aarch64 主机」一节

---

## 6. Windows x64（分支 `win-amd64`）

`win-amd64` 目前仍基于 v1.7.9-1 基线，尚未跟进到 v1.7.10。跟进方式见第 8 节：
`git checkout win-amd64 && git rebase baseline-v1.7.10`，然后按 `build_win.bat` 重编并验证。

---

## 7. 发布与下载

产物不进入 Git，只作为 GitHub release asset：

- Linux arm64：[`crossdesk-linux-arm64-20261212`](https://github.com/wangma/crossdesk/releases/tag/crossdesk-linux-arm64-20261212)
- Android arm64：[`crossdesk-android-arm64-20261212`](https://github.com/wangma/crossdesk/releases/tag/crossdesk-android-arm64-20261212)

每个 release 附带 `.sha256` 校验文件与构建说明。

---

## 8. 升级基线流程

```bash
# 1. 拉上游新版本，建新基线
git remote add upstream https://github.com/kunkundi/crossdesk.git   # 一次性
git fetch upstream
git checkout -b baseline-v1.8.0 upstream/<tag>

# 2. 改 .gitmodules 指向 fork，忽略产物规则保持不变
#    （从 baseline-v1.7.10 cherry-pick 这两个文件的改动最省事）
git cherry-pick <baseline-v1.7.10 的基线提交>

# 3. 各平台分支 rebase
git checkout linux-arm64-v1.8.0 && git rebase baseline-v1.8.0
git checkout android-v1.8.0     && git rebase baseline-v1.8.0

# 4. 重新编译验证（至少各编一次），再打新的附注 tag
```

子模块更新：先在 `wangma/minirtc` 推新提交，再在各平台分支
`git add deps/submodules/minirtc` 更新 pin。

---

## 9. 常见问题

| 现象 | 处理 |
|---|---|
| `libslint_cpp.so not found`（宿主 ldd） | 正常，库在 deb 的 `/usr/lib/crossdesk`，用启动器运行 |
| `gcc-10 not found` | 本发布线不需要 gcc-10，脚本默认用系统 GCC |
| Android 构建报 aapt2 崩溃 / `Exec format error`（aarch64 主机） | 需要 box64 包装 aapt2，见第 5 节 |
| Android 报 glib `libelf` 相关错误 | 子模块 pin 必须 ≥ `4988cf6`（含 `-Dlibelf=disabled`） |
| `xmake: command not found` | 安装 xmake ≥ 3.1.1（脚本会检查） |

---

## 10. 目录约定

构建脚本均**自定位**（以脚本所在目录为源码根），仓库 clone 到任何路径都能直接运行；
产物落在仓库内的 `build/`、`dist/` 与仓库根目录，均已被 `.gitignore` 忽略。
