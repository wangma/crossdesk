# CrossDesk 构建说明（Windows x64 · v1.7.10 发布线）

本仓库是上游 `kunkundi/crossdesk` 的 fork。所有构建所需源码（含 `minirtc`
子模块）都在 `wangma` 名下，**构建过程不访问上游仓库**。

---

## 1. 分支模型

```
baseline-v1.7.10      ← 上游 tag v1.7.10 原样 + .gitmodules 指向 fork + 产物忽略规则
        │
        ├── win-amd64-v1.7.10    ← 基线 + build_win.bat（本分支，已实测）
        ├── linux-arm64-v1.7.10  ← 基线 + build_linux.sh（已实测）
        └── android-v1.7.10      ← 基线 + build_android.sh（已实测）
```

| 分支 | 基线之上新增 |
|---|---|
| `baseline-v1.7.10` | `.gitmodules`（minirtc → `wangma/minirtc`）、`.gitignore`（忽略 `*.deb/*.apk/*.aab/*.rpm`、`/dist/`） |
| `win-amd64-v1.7.10` | `build_win.bat`、`xmake.lua`（Windows 适配）、`targets.lua`（`wm-` 前缀）、`BUILD_NOTES.md`、`SYNC_GUIDE.md`、子模块 pin |
| `linux-arm64-v1.7.10` | `build_linux.sh`、`BUILD_NOTES.md`、`SYNC_GUIDE.md`、子模块 pin |
| `android-v1.7.10` | `build_android.sh`、`scripts/setup_box64_android.sh`、`BUILD_NOTES.md`、`SYNC_GUIDE.md`、子模块 pin |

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

### 3.1 crossdesk 仓库（Windows 分支）

| 文件 | 改动 | 原因 |
|---|---|---|
| `.gitmodules` | `kunkundi/minirtc` → `wangma/minirtc` | 构建不依赖上游 |
| `.gitignore` | 忽略 `*.apk`、`*.aab`、`*.deb`、`*.rpm`、`/dist/` | 产物只作为 release asset |
| `xmake.lua` | Windows 下禁用 ninja cmake 生成器 | 避免 `CMakeFiles/rules.ninja` try_compile 失败 |
| `apps/desktop/xmake/targets.lua` | `set_basename("wm-crossdesk")` | 产物命名为 `wm-crossdesk.exe`，与上游区分 |
| `build_win.bat` | 新增 | 一键配置 + 编译（自定位，clone 到任意路径可运行） |
| `BUILD_NOTES.md` / `SYNC_GUIDE.md` | 新增 | 构建说明与协作约定 |

### 3.2 minirtc 仓库（`wangma/minirtc`，分支 `wm-build-v1.7.10`）

| 提交 | 改动 | 原因 |
|---|---|---|
| `4988cf6` | `thirdparty/glib/xmake.lua`：android/harmony 下加 `-Dlibelf=disabled` | Android sysroot 没有 libelf；否则 meson 会拾取宿主 libelf，编译 `gresource-tool.c` 失败 |
| `2ded888` | `thirdparty/{libopus,libyuv,openfec}/xmake.lua` | Windows 本地构建适配（LNK1000 / cmake 链接探测） |

**Windows 产物对应 `2ded888`**（含 Windows 适配）。

---

## 4. 环境要求

| 组件 | 版本 |
|---|---|
| Visual Studio | **2022 Community**（MSVC x64） |
| xmake | **≥ 3.1.1** |
| CMake | **3.29.6**（3.30/4.0 会触发 rules.ninja 报错） |
| Ninja | **1.12.1** |
| 系统 | Windows 10/11 x64 |

> CMake 3.29.6 + ninja 1.12.1 可放在 `TOOLS_DIR`（脚本内可改），或直接放 PATH。

---

## 5. 构建

```bat
git clone -b win-amd64-v1.7.10 git@github.com:wangma/crossdesk.git
cd crossdesk
git submodule update --init --recursive

build_win.bat            :: 配置 + 编译（release）
build_win.bat config     :: 仅配置
build_win.bat build      :: 仅编译（复用已有配置）
build_win.bat clean      :: 清理 build 目录后重编
```

**默认配置**（与已发布产物一致）
```
CROSSDESK_VERSION=1.7.10  USE_CUDA=false  toolchain=msvc  arch=x64  mode=release
```

**产物**
```
build\windows\x64\release\wm-crossdesk.exe
```

**校验**
```bat
certutil -hashfile build\windows\x64\release\wm-crossdesk.exe SHA256
```

---

## 6. 运行

```bat
build\windows\x64\release\wm-crossdesk.exe
```

---

## 7. 发布与下载

产物不进入 Git，只作为 GitHub release asset：

- Windows x64：[`crossdesk-win-amd64-20261212`](https://github.com/wangma/crossdesk/releases/tag/crossdesk-win-amd64-20261212)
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

# 3. 各平台分支基于新基线重建（cherry-pick 平台适配提交）
git checkout -b win-amd64-v1.8.0 baseline-v1.8.0
git cherry-pick <win-amd64-v1.7.10 的 Windows 适配提交>

# 4. 重新编译验证（至少各编一次），再打新的附注 tag
```

子模块更新：先在 `wangma/minirtc` 推新提交，再在各平台分支
`git add deps/submodules/minirtc` 更新 pin。

---

## 9. 常见问题

| 现象 | 处理 |
|---|---|
| `CMakeFiles\rules.ninja` try_compile 失败 | 用 CMake 3.29.6（不要 3.30/4.0），脚本已 pin |
| `vcvarsall.bat not found` | 改脚本内 `VS_VCVARS` 指向本机 VS 2022 路径 |
| `xmake: command not found` | 安装 xmake ≥ 3.1.1（脚本会检查） |
| minirtc 编译报 LNK1000 / 链接探测失败 | 子模块必须 pin 到 `2ded888`（含 Windows 适配） |
| 产物名不是 `wm-crossdesk.exe` | 确认 `targets.lua` 含 `set_basename("wm-crossdesk")` |

---

## 10. 目录约定

构建脚本均**自定位**（以脚本所在目录为源码根），仓库 clone 到任何路径都能直接运行；
产物落在仓库内的 `build\`，已被 `.gitignore` 忽略。
