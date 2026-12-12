# CrossDesk 同步指南（v1.7.10 发布线）

> 本文件说明我们如何基于上游 fork 建立**自己的发布线**：基线怎么来的、各平台分支
> 怎么编、产物发布到哪里、以及三台机器之间如何协作。
>
> 规则遵循 [`wangma/fork-playbook`](https://github.com/wangma/fork-playbook)：
> 源码自包含、一键构建、附注 tag、产物只进 release、登记 `adopters.json`。

---

## 一、总体结构

```
上游 kunkundi/crossdesk  ──fork──►  wangma/crossdesk
                                     ├── baseline-v1.7.10     （固定基线，不直接编译）
                                     ├── linux-arm64-v1.7.10  （已实测）
                                     ├── android-v1.7.10      （已实测）
                                     └── win-amd64            （旧基线 v1.7.9-1，待跟进）

上游 kunkundi/minirtc    ──fork──►  wangma/minirtc
                                     └── wm-build-v1.7.10     （构建适配 + glib 修复）
```

- **基线可升级**：上游出新版本 → 建 `baseline-vX.Y.Z` → 平台分支 rebase。
- **换机器即编**：`git clone -b <平台分支>` + `git submodule update --init` + 跑脚本。
- **不依赖上游**：代码、子模块、工具链脚本全在自己的仓库。

---

## 二、当前状态（2026-12-12）

| 项目 | 值 |
|---|---|
| 上游版本 | **v1.7.10**（tag commit `78ce34a`） |
| 基线分支 | `baseline-v1.7.10` @ `564ff86` |
| 基线差异 | 仅 `.gitmodules`（指向 fork）+ `.gitignore`（忽略产物） |
| minirtc 分支 | `wangma/minirtc` @ `wm-build-v1.7.10`（tip `2ded888`） |
| minirtc pin | `2ded888`（`4988cf6` 的 glib `-Dlibelf=disabled` + Windows 适配） |
| Linux release | [`crossdesk-linux-arm64-20261212`](https://github.com/wangma/crossdesk/releases/tag/crossdesk-linux-arm64-20261212) |
| Android release | [`crossdesk-android-arm64-20261212`](https://github.com/wangma/crossdesk/releases/tag/crossdesk-android-arm64-20261212) |

### 分支一览

| 分支 | 内容 | 状态 |
|---|---|---|
| `baseline-v1.7.10` | 上游 v1.7.10 原样 + 子模块指向 fork + 产物忽略 | 基线，不直接编译 |
| `linux-arm64-v1.7.10` | `build_linux.sh`（配置/编译/deb 打包）、`BUILD_NOTES.md` | ✅ OrangePi 5 Plus 实测 |
| `android-v1.7.10` | `build_android.sh`（native + APK + 校验）、`BUILD_NOTES.md` | ✅ 实测（aarch64 主机经 box64） |
| `win-amd64` | v1.7.9-1 基线 + `build_win.bat` | ⏳ 待跟进 v1.7.10 |

> `baseline`、`dev`、`baseline-v1.7.9-1`、`linux-arm64`、`android` 是历史分支，保留不动。

---

## 三、各端怎么编

### Linux / Ubuntu arm64（已实测）
```bash
git clone -b linux-arm64-v1.7.10 git@github.com:wangma/crossdesk.git
cd crossdesk
git submodule update --init --recursive
./build_linux.sh deps       # 首次装依赖
./build_linux.sh            # 配置 + 编译 + 打包两个 deb
```
产物：`build/linux/arm64/release/crossdesk`、
`crossdesk-linux-arm64-1.7.10.deb`、`crossdesk-virtual-desktop-xfce-linux-arm64-1.7.10.deb`

### Android arm64（已实测）
```bash
git clone -b android-v1.7.10 git@github.com:wangma/crossdesk.git
cd crossdesk
git submodule update --init --recursive
export ANDROID_HOME=/path/to/android-sdk
./build_android.sh          # native + debug + release + 校验 + 归档到 dist/
```
产物：`dist/crossdesk-android-arm64-{unsigned,debug}-1.7.10.apk`
（gradle 原始输出在 `apps/android/app/build/outputs/apk/`）

> aarch64 主机额外要求：box64 + `android.aapt2FromMavenOverride`，
> 详见 `android-v1.7.10` 分支的 `BUILD_NOTES.md`。

### Windows x64（待跟进）
```bat
git clone -b win-amd64 git@github.com:wangma/crossdesk.git
git submodule update --init --recursive
build_win.bat
```
跟进到 v1.7.10：`git rebase baseline-v1.7.10` 后重编验证。

---

## 四、发布规则

1. **产物不进 Git**：`.gitignore` 已忽略 `*.apk/*.aab/*.deb/*.rpm` 与 `/dist/`，
   历史上文档里的 `git add -A` 做法已废弃（会把 100+ MB 产物提交进仓库）。
2. **附注 tag**：`<project>-<target>-<YYYYMMDD>`，例：
   `crossdesk-linux-arm64-20261212`、`crossdesk-android-arm64-20261212`。
3. **release 必须包含**：产物本体 + `.sha256` 校验文件 + 构建说明
   （来源仓库、分支、commit、构建日期、适用平台、校验值）。
4. release 为正式发布（非 draft / prerelease），BUILD_NOTES 中给出下载链接。
5. 新增仓库完成后，在 `wangma/fork-playbook` 的 `adopters.json` 与 README 表格登记。

---

## 五、协作约定

1. **分支即平台**：Windows 只动 `win-amd64`，Linux 只动 `linux-arm64-v1.7.10`，
   Android 只动 `android-v1.7.10`。
2. **公共改动走基线**：三端共用的改动放基线，再让平台分支 rebase。
3. **子模块同步**：minirtc 有更新 → 先在 `wangma/minirtc` 推提交 →
   各平台分支 `git add deps/submodules/minirtc` 更新 pin → 重编验证。
4. **不覆盖本地实现**：禁止 `git reset --hard upstream/master`。
5. **升级基线**：见 `BUILD_NOTES.md` 第 8 节。

---

## 六、待办清单

- [x] fork crossdesk / minirtc，源码与子模块全部自包含
- [x] 建 `baseline-v1.7.10`
- [x] `linux-arm64-v1.7.10` 实测通过并产出 deb
- [x] `android-v1.7.10` 实测通过并产出 APK
- [x] minirtc `wm-build-v1.7.10`（含 glib 修复）
- [x] 发布 linux-arm64 / android-arm64 两个 release
- [ ] `win-amd64` rebase 到 `baseline-v1.7.10` 并出 Windows release
- [ ] 后续上游版本按同样流程升级基线

---

## 七、关键文件索引

| 文件 | 作用 | 所在分支 |
|---|---|---|
| `.gitmodules` | 子模块指向 `wangma/minirtc` | 全部分支 |
| `.gitignore` | 忽略构建产物与 release 产物 | 全部分支 |
| `build_linux.sh` | Linux 一键构建 + deb 打包（实测） | `linux-arm64-v1.7.10` |
| `build_android.sh` | Android 一键构建 + APK 校验（实测） | `android-v1.7.10` |
| `build_win.bat` | Windows 构建脚本 | `win-amd64` |
| `BUILD_NOTES.md` | 环境、依赖、命令、产物、FAQ、修改清单 | 平台分支 |
| `SYNC_GUIDE.md` | 本文件，发布线与协作约定 | 平台分支 |
