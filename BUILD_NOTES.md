# CrossDesk 构建说明（Android arm64 · v1.7.10 发布线）

本仓库是上游 `kunkundi/crossdesk` 的 fork。所有构建所需源码（含 `minirtc`
子模块）都在 `wangma` 名下，**构建过程不访问上游仓库**。

---

## 1. 分支模型

```
baseline-v1.7.10      ← 上游 tag v1.7.10 原样 + .gitmodules 指向 fork + 产物忽略规则
        │
        ├── android-v1.7.10      ← 基线 + build_android.sh（本分支，已实测）
        ├── linux-arm64-v1.7.10  ← 基线 + build_linux.sh（已实测）
        └── win-amd64            ← 仍是 v1.7.9-1 基线，待跟进
```

---

## 2. 基线

| 项目 | 值 |
|---|---|
| 上游仓库 | `kunkundi/crossdesk` |
| 基线版本 | **v1.7.10**（tag commit `78ce34a`） |
| 基线分支 | `baseline-v1.7.10` @ `564ff86` |
| 基线差异 | `.gitmodules` 指向 `wangma/minirtc`；`.gitignore` 忽略 `*.apk/*.aab/*.deb/*.rpm`、`/dist/` |
| 子模块 pin | `2ded888`（`wangma/minirtc` 分支 `wm-build-v1.7.10`；含 `4988cf6` 的 glib 修复） |

---

## 3. 相对上游的修改清单

### 3.1 crossdesk 仓库

| 文件 | 改动 | 原因 |
|---|---|---|
| `.gitmodules` | `kunkundi/minirtc` → `wangma/minirtc` | 构建不依赖上游 |
| `.gitignore` | 忽略 `*.apk`、`*.aab`、`*.deb`、`*.rpm`、`/dist/` | 产物只作为 release asset |
| `build_android.sh` | 新增 | 一键：native → APK → 校验 → 归档 |
| `scripts/setup_box64_android.sh` | 新增 | aarch64 主机把 x86_64 构建工具包进 box64 |
| `BUILD_NOTES.md` / `SYNC_GUIDE.md` | 新增 | 构建说明与协作约定 |

### 3.2 minirtc 仓库（`wangma/minirtc` @ `wm-build-v1.7.10`）

| 提交 | 改动 | 原因 |
|---|---|---|
| `4988cf6` | `thirdparty/glib/xmake.lua`：android/harmony 下加 `-Dlibelf=disabled` | Android sysroot 没有 libelf；否则 meson 会拾取宿主 libelf，编译 `gresource-tool.c` 失败 |
| `2ded888` | `thirdparty/{libopus,libyuv,openfec}/xmake.lua` | Windows 本地构建适配（不影响 Android） |

**子模块实际 pin 是 `2ded888`**（`4988cf6` + Windows 适配）。`2ded888` 的三处改动只影响 Windows 主机的 thirdparty 构建（CMake `try_compile` 探测、libyuv 头文件安装兜底、去掉链接型 `on_test`），Android 交叉编译行为与 `4988cf6` 相同。

---

## 4. 环境要求

| 组件 | 版本 |
|---|---|
| Android SDK | `platform-tools`、`platforms;android-36.1`、`build-tools;36.0.0` |
| Android NDK | `28.2.13676358` |
| JDK | **17** |
| Python | 3.x（`build_native.py`） |
| xmake | **≥ 3.1.1**（实测 3.1.3） |
| Gradle | 使用仓库自带 `gradlew` |
| 宿主机 | x86_64 可直接编；**aarch64 需要 box64**（见第 6 节） |

SDK 组件安装：
```bash
sdkmanager "platform-tools" "platforms;android-36.1" \
           "build-tools;36.0.0" "ndk;28.2.13676358"
```

---

## 5. 构建（x86_64 主机）

```bash
git clone -b android-v1.7.10 git@github.com:wangma/crossdesk.git
cd crossdesk
git submodule update --init --recursive

export ANDROID_HOME=/path/to/android-sdk
./build_android.sh            # native + debug + release + verify + stage
```

可用动作：

```bash
./build_android.sh native     # 只编 native 库
./build_android.sh debug      # native + debug APK
./build_android.sh release    # native + release（未签名）APK
./build_android.sh verify     # 校验已有 APK（版本号/架构/16KB 对齐）
./build_android.sh stage      # 复制到 dist/ 并生成 SHA256SUMS
./build_android.sh clean      # gradle clean 后重编
./build_android.sh sdk        # 打印所需 SDK 组件
DRY_RUN=1 ./build_android.sh  # 只打印将执行的命令
```

版本由脚本通过 Gradle 属性传入（与官方 CI 一致）：
`-PcrossdeskVersionName=1.7.10 -PcrossdeskVersionCode=9`。
可用 `CROSSDESK_VERSION` / `CROSSDESK_VERSION_CODE` 覆盖。


---

## 6. aarch64 主机（box64，本发布线的实测方式）

NDK 只提供 `linux-x86_64` 的 LLVM 工具链，SDK 的 `aapt2/aidl/zipalign` 也是
x86_64 二进制，因此在 aarch64 机器上必须用 **box64** 执行它们
（qemu-user 不行：本机内核没有 binfmt_misc，而 clang 会 fork `cc1`/`ld.lld`，
qemu-user 只能通过内核 binfmt 处理 exec；box64 自己拦截 execve）。

```bash
# 1) 准备 box64（发行包或源码编译），确认可执行
~/box64/bin/box64 --version

# 2) 一键包装 NDK 工具链 + SDK 构建工具 + AGP 的 aapt2
export ANDROID_HOME=/path/to/android-sdk
export BOX64_BIN=$HOME/box64/bin/box64
./scripts/setup_box64_android.sh            # 应用（幂等，原地改 SDK）
./scripts/setup_box64_android.sh --check    # 检查当前状态

# 3) 正常构建
./build_android.sh
```

脚本做的事：

1. `ndk/28.2.13676358/toolchains/llvm/prebuilt/linux-x86_64/bin` → 真实二进制
   移到 `bin.x86_64/`，原位写入 box64 包装脚本（共 181 个工具）。
2. `build-tools/36.0.0/{aapt2,aidl,zipalign}` → 真实二进制改名 `*.x86_64`，
   原位写入包装脚本。
3. 生成 `~/android-box64/aapt2` 包装，并在 `~/.gradle/gradle.properties` 写入
   `android.aapt2FromMavenOverride=$HOME/android-box64/aapt2`
   （AGP 自己下载 aapt2，不认 SDK 里的那份）。

**实测数据**（OrangePi 5 Plus，RK3588）：

- native 库 `libcrossdesk_android.so` 单次编译约 **18 分钟**（`build ok, spent 1089.6s`）
- 产物 `arm64-v8a`，27,995,152 字节
- Gradle 阶段（debug + release）约 10 分钟

> 这条路径只适合偶尔出包；日常出包建议用 x86_64 机器或 CI。
> `build_android.sh` 会在非 x86_64 主机上预检 box64 与 aapt2 override，
> 缺失时直接给出提示并退出（可用 `SKIP_HOST_CHECK=1` 跳过）。

---

## 7. 产物与校验

```
apps/android/app/build/outputs/apk/release/app-release-unsigned.apk
apps/android/app/build/outputs/apk/debug/app-debug.apk

dist/crossdesk-android-arm64-unsigned-1.7.10.apk   ← 与上面 release 相同内容
dist/crossdesk-android-arm64-debug-1.7.10.apk      ← 与上面 debug 相同内容
dist/SHA256SUMS
```

校验（`./build_android.sh verify` 已内置）：

```bash
python3 -B apps/android/test/verify_apk.py <apk> \
  --aapt2 "$ANDROID_HOME/build-tools/36.0.0/aapt2" \
  --version-name 1.7.10 --version-code 9
"$ANDROID_HOME/build-tools/36.0.0/apksigner" verify <debug.apk>
sha256sum dist/*.apk
```

实测输出：

```
PASS: app-release-unsigned.apk: versionName=1.7.10, versionCode=9
PASS: app-release-unsigned.apk: arm64, 16 KB ELF/ZIP alignment, privacy policy and source metadata
PASS: app-debug.apk: versionName=1.7.10, versionCode=9
PASS: app-debug.apk: arm64, 16 KB ELF/ZIP alignment, privacy policy and source metadata
apksigner verify (debug): OK
```

已发布产物的 sha256：

| 文件 | sha256 |
|---|---|
| `crossdesk-android-arm64-unsigned-1.7.10.apk` | `90952d9bb9a7aac7fc35be77688b813ab5673104cb079fdc938eb340a74b57fc` |
| `crossdesk-android-arm64-debug-1.7.10.apk` | `b26c67291a8834666a2888b02dddfe39665ffe7e4ac31155974125ac987807e9` |

**release APK 未签名**：需要签名才能安装到设备，例如
```bash
apksigner sign --ks my-release.jks --out signed.apk dist/crossdesk-android-arm64-unsigned-1.7.10.apk
```
debug APK 使用调试签名，可直接 `adb install`。

---

## 8. 发布与下载

- Android arm64：[`crossdesk-android-arm64-20261212`](https://github.com/wangma/crossdesk/releases/tag/crossdesk-android-arm64-20261212)
- Linux arm64：[`crossdesk-linux-arm64-20261212`](https://github.com/wangma/crossdesk/releases/tag/crossdesk-linux-arm64-20261212)

产物不进入 Git，只作为 release asset（附 `.sha256`）。

---

## 9. 常见问题

| 现象 | 处理 |
|---|---|
| `Exec format error` / aapt2 崩溃（aarch64 主机） | 先跑 `./scripts/setup_box64_android.sh` |
| Gradle 仍用 x86_64 aapt2 | 检查 `~/.gradle/gradle.properties` 是否有 `android.aapt2FromMavenOverride` |
| glib 报 `libelf` 相关错误 | 子模块 pin 必须 ≥ `4988cf6`（`git submodule update --init --recursive`） |
| `Install Android NDK 28.2.13676358 using SDK Manager` | NDK 版本不符，按第 4 节安装 |
| 版本号不对 | `./build_android.sh` 会传 `-PcrossdeskVersionName/-Code`；不要直接跑 `./gradlew` |
| 构建极慢（aarch64 + box64） | 正常，native 约 18 分钟；建议换 x86_64 机器 |

---

## 10. 升级基线流程

```bash
git fetch upstream
git checkout -b baseline-v1.8.0 upstream/<tag>
git cherry-pick <baseline-v1.7.10 的基线提交>   # 同步 .gitmodules/.gitignore 规则

git checkout -b android-v1.8.0 baseline-v1.8.0
git checkout android-v1.7.10 -- build_android.sh scripts/setup_box64_android.sh

git add deps/submodules/minirtc                 # 更新子模块 pin
git commit -m "build(android): rebase v1.8.0"
# 重编 + verify，再打新的附注 tag
```

Linux / Windows 的构建方式见对应分支的 `BUILD_NOTES.md`。
