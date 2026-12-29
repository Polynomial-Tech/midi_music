#!/bin/zsh
# 在隔离副本验证工作树，不签名，不上传，不改本地工程和锁文件。
set -euo pipefail

usage() {
  print -r -- '用法  tool/verify_local_ios.zsh [test|all|build|ios15] [输出.zip]'
  print -r -- 'test  运行候选应用及三个包的检查（默认）'
  print -r -- 'all   同时检查根目录旧应用和候选应用，不编译原生包'
  print -r -- 'build 用工程原有部署目标构建未签名候选并审计'
  print -r -- 'ios15 单独构建 Pods 与 Runner，临时指定 iOS 15.0，用于本机兼容性排查'
}

mode=${1:-test}
case "$mode" in
  -h|--help) usage; exit 0 ;;
  test|all|build|ios15) ;;
  *) usage >&2; exit 2 ;;
esac
if (( $# > 2 )) || [[ ( "$mode" == test || "$mode" == all ) && $# -gt 1 ]]; then
  usage >&2
  exit 2
fi
archive=""
if (( $# == 2 )); then
  archive=${2:a}
  if [[ "$archive" != *.zip || -e "$archive" || -L "$archive" || ! -d "${archive:h}" ]]; then
    print -u2 -- '输出必须是新 .zip 路径，且父目录已经存在。'
    exit 2
  fi
fi

cd "${0:A:h:h}"
if [[ -n "$(git ls-files -u)" ]]; then
  print -u2 -- '当前工作树仍有合并冲突，请先解决。'
  exit 1
fi
if [[ -n "${FLUTTER_ROOT:-}" ]]; then
  export PATH="$FLUTTER_ROOT/bin:$PATH"
fi
flutter --version
print -r -- "基线 $(git rev-parse --short HEAD)，检查当前磁盘上的源码。"

scratch=$(mktemp -d "${TMPDIR:-/tmp}/k478-local.XXXXXXXX")
scratch=${scratch:A}
trap 'rm -rf -- "$scratch"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
python3 - "$scratch/src" "$mode" <<'PY'
from pathlib import Path
import os, shutil, subprocess, sys

out = Path(sys.argv[1])
paths = [
    "apps/testflight_ios", "packages/core_midi_input", "packages/k478_practice",
    "packages/score_follow", "tool/test_verify_testflight_ios_bundle.sh",
    "tool/verify_testflight_ios_bundle.sh", "docs/evidence/k478_page_sha256.txt",
]
if sys.argv[2] == "all":
    paths.extend(["lib", "test", "assets", "pubspec.yaml", "pubspec.lock", "analysis_options.yaml"])
else:
    paths.append("assets/midi/mozart_k478_piano_quartet.mid")
files = subprocess.check_output([
    "git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", *paths,
])
for name in files.split(b"\0"):
    if not name:
        continue
    path = Path(os.fsdecode(name))
    if not path.is_file() or path.name.startswith(".env"):
        continue
    if not path.resolve().is_relative_to(Path.cwd()):
        raise SystemExit(f"拒绝复制指向工作树外的路径 {path}")
    (out / path).parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(path, out / path)
PY
cd "$scratch/src"

function verify_flutter_module() {
  local module=$1
  shift
  (
    cd "$module"
    print -r -- "检查 $module"
    flutter pub get "$@"
    dart format --output=none --set-exit-if-changed lib test
    flutter analyze --no-pub
    flutter test --no-pub -r expanded
  )
}

if [[ "$mode" == all ]]; then
  verify_flutter_module . --enforce-lockfile
fi
verify_flutter_module packages/core_midi_input
verify_flutter_module packages/k478_practice
(
  cd packages/score_follow
  print -r -- '检查 packages/score_follow'
  dart pub get
  dart format --output=none --set-exit-if-changed lib test tool
  dart analyze
  dart test -r expanded
  dart run tool/benchmark.dart
)
verify_flutter_module apps/testflight_ios --enforce-lockfile
shasum -a 256 -c docs/evidence/k478_page_sha256.txt
tool/test_verify_testflight_ios_bundle.sh
if [[ "$mode" == test || "$mode" == all ]]; then
  print '检查已完成。此次没有生成 iOS 应用。'
  exit 0
fi

host=apps/testflight_ios
cp "$host/ios/Podfile.lock" "$scratch/original.lock"
function check_pod_lock() {
  local lock="$host/ios/Podfile.lock"
  if cmp -s "$scratch/original.lock" "$lock"; then
    return 0
  fi
  diff -u "$scratch/original.lock" "$lock" >&2 || true
  if [[ "$mode" == ios15 ]]; then
    # 蓝牙配对加入后，本地插件的 podspec 已更新，主线锁文件还保留旧摘要。
    # 仅允许排查模式下这一行的已知替换，其他内容必须逐字节相同。
    sed 's/^  core_midi_input: 693aab0592f8887f8f083c9af6dcf1d280eab425$/  core_midi_input: 9b49fd1194da138d989d05ae08dd9208f6639f99/' \
      "$scratch/original.lock" > "$scratch/known.lock"
    if cmp -s "$scratch/known.lock" "$lock"; then
      print -u2 -- '仅临时副本的 core_midi_input 校验值发生已知变化，不能视为锁文件一致。'
      return 0
    fi
  fi
  print -u2 -- 'CocoaPods 锁文件有未批准的变化，已停止构建验收。'
  return 1
}
if [[ "$mode" == build ]]; then
  (cd "$host" && flutter build ios --release --no-codesign --no-pub)
  check_pod_lock
  app="$host/build/ios/iphoneos/Runner.app"
else
  print '本次通过命令行指定最低 iOS 15.0，仅用于本机验证。'
  (cd "$host/ios" && pod install --no-repo-update)
  check_pod_lock
  (
    cd "$host/ios"
    common=(-configuration Release -sdk iphoneos -destination 'generic/platform=iOS'
      -derivedDataPath "$scratch/derived" IPHONEOS_DEPLOYMENT_TARGET=15.0
      CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO)
    xcodebuild -project Pods/Pods.xcodeproj -scheme Pods-Runner "${common[@]}" build
    xcodebuild -project Runner.xcodeproj -scheme Runner "${common[@]}" BUILD_DIR="$PWD/build" build
  )
  app="$host/ios/build/Release-iphoneos/Runner.app"
fi
tool/verify_testflight_ios_bundle.sh "$app"
print -r -- "实际最低 iOS $(/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$app/Info.plist")"
if [[ -n "$archive" ]]; then
  ditto -c -k --keepParent "$app" "$scratch/Runner.zip"
  # 目标已存在时拒绝覆盖，即使有其他进程在构建期间创建了它。
  (setopt noclobber; cat "$scratch/Runner.zip" > "$archive")
  shasum -a 256 "$archive"
fi
print '未签名构建与包审计完成。仍需真机音频、USB MIDI 和签名验收。'
