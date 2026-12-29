# 在 Mac 上验证 K.478

在仓库根目录运行。使用项目 CI 对应的 Flutter 3.44.1 和 Dart 3.12.1。若机器上有多个 SDK，可在本次命令前设置 `FLUTTER_ROOT=/path/to/flutter`。还需要 Python 3.9+、Xcode 和 CocoaPods。脚本不需要证书、Apple 账号或 GitHub 写入权限。

| 目的 | 本机命令 |
|---|---|
| 改界面或播放器后先验证行为 | `tool/verify_local_ios.zsh test` |
| 分支合并前同时检查旧应用、候选应用和三个包 | `tool/verify_local_ios.zsh all` |
| 准备合并前验证 iPhone 构建和包内容 | `tool/verify_local_ios.zsh build "$HOME/K478-local.zip"` |
| 在 Xcode 无法识别工作区时单独验证两个工程 | `tool/verify_local_ios.zsh ios15 "$HOME/K478-ios15.zip"` |

后两个命令会先做第一行的检查。省略 ZIP 路径时只做验证，不保留产物。指定路径时必须使用尚不存在的文件名。输入取自当前 Git 工作树，包括未提交的源码和未被忽略的新文件。脚本在临时副本解析依赖、运行检查和构建，退出时清理该副本。命令发现未解决的合并冲突会直接停止。

## 怎样读结果

- 三个包分别做格式、分析和测试。纯 Dart 跟随包还运行固定的模拟场景。候选应用使用 `flutter pub get --enforce-lockfile`。如果 SDK 版本不匹配，切换到对应版本后重跑，保留锁文件。
- 脚本校验随包的 21 个 PNG 哈希。界面显示第三乐章的 9 页。需要从 PDF 重新生成比对时，另用项目核验过的 Poppler 26.05.0 运行 `tool/verify_k478_score_pages.sh`。
- `build` 使用工程的部署目标，临时副本的 CocoaPods 锁文件只要有变更就会失败。`ios15` 在命令行指定 iOS 15.0，分别编译 Pods 和 Runner。这个排查模式只允许蓝牙配对改动引起的本地 `core_midi_input` 已知校验值变化，其他差异一律中止。通过排查模式无法证明锁文件完全一致或兼容 iOS 13。不要直接复制临时锁文件。
- 构建后脚本检查真实 Runner.app 的平台、框架、权限、隐私清单和资产。ZIP 内是未签名的应用，不能直接安装。真机声音、蓝牙延迟、USB 拔插、签名 Archive 和 Privacy Report 仍按[验收清单](../release_checklist.md)分别验证。

## 与云端检查的分工

Linux 能检查 Dart、Flutter 测试、资产哈希和旧应用 Android 构建。iOS 原生代码、CocoaPods 和 Xcode 构建放在 Mac 上验证。根目录是旧应用，它的测试和构建独立于候选应用。`all` 会在临时目录分别检查两套应用。改到根目录 `lib/` 时，旧应用的原生构建仍需在根目录单独运行 `flutter pub get --enforce-lockfile` 及 `flutter build ios --release --no-codesign`。

在本机运行这些命令不会占用 Actions 额度。现有推送和 PR 工作流仍会启动云端任务。签名和上传继续由发布负责人单独执行。
