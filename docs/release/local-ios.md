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
- `build` 使用工程的部署目标。`ios15` 在命令行指定 iOS 15.0，分别编译 Pods 和 Runner，适合排查本机 Xcode 工作区问题。两个模式都要求 CocoaPods 锁文件完全一致。`ios15` 通过后仍需另验 iOS 13 兼容性。
- 构建后脚本检查真实 Runner.app 的平台、框架、权限、隐私清单和资产。ZIP 内是未签名的应用，不能直接安装。真机声音、蓝牙延迟、USB 拔插、签名 Archive 和 Privacy Report 仍按[验收清单](../release_checklist.md)分别验证。

## 与云端检查的分工

代码推送和 PR 只自动运行 [Flutter 工作流](../../.github/workflows/flutter.yml) 的五项 Linux 检查，删除分支时跳过。这些检查覆盖两套应用和三个包的格式、分析与测试，以及旧应用 Android 构建、分谱哈希和跟随基准。Linux 检查通过后仍需在 Mac 上验证原生构建。

日常开发优先使用本机命令，不消耗 Actions 运行时间。`all` 会在临时目录分别检查两套应用。改到根目录 `lib/` 时，旧应用的原生构建需在根目录单独运行 `flutter pub get --enforce-lockfile` 及 `flutter build ios --release --no-codesign`。

需要云端复核时，打开 **Actions → iOS Build Check → Run workflow**，选定要检查的分支和目标。

| 目标 | 手动运行的内容 |
|---|---|
| `candidate`（默认） | K.478 未签名 Release 构建、锁文件检查、包审计自测和实际 Runner.app 审计 |
| `legacy` | 旧应用未签名 Release 构建 |
| `both` | 分别启动上述两项 macOS 任务 |

[iOS Build Check](../../.github/workflows/ios-build-check.yml) 不签名、不上传，也不会触发发布流程。需要侧载包时另见[未签名 IPA](ios-sideload.md)。正式发布由负责人单独手动运行 [iOS TestFlight](ios-testflight-ci.md)，仅验证导出时请明确将 `upload` 设为 `false`。
