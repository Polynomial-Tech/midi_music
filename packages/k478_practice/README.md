# k478_practice

面向 iOS TestFlight 候选的 K.478 功能包。它把可以发布的最小路径从根目录
开发 host 中隔离出来，避免将遗留功能或原生权限一并带入测试包。

## 包含内容

- 内置 `mozart_k478_piano_quartet.mid` 解析、时间线与变速调度；
- USB CoreMIDI 从曲首跟随和无需连接电子琴的定速排练
- Rondo 的 9 页钢琴分谱、手动翻页和缩放
- 只播放小提琴、中提琴与大提琴轨，中提琴声部暂用小提琴音色
- 基于 `flutter_midi_pro 4.0.4` 的显式 iOS 音频会话与生命周期。

## 不包含内容

- 泛 MIDI 导入、文件选择、MusicXML/OMR；
- 麦克风跟随、音高检测、麦克风权限；
- 在线下载的 SoundFont；
- 钢琴 Program 0 的 App 内音频。

K.478 的轨道 1、2、3 是弦乐，轨道 4、5 是钢琴。播放器会在 Program
Change、Note On、Note Off 进入引擎前过滤钢琴轨；回归测试覆盖此边界。

## 从哪里开始

在 `apps/testflight_ios` 打开候选。第一次试用可以选「固定速度」，不需要先接琴。默认段落让弦乐先奏，方便立即检查音量。「停止」回到段首并停住，「重来」立即从段首播放。两者都保留速度和音量。播放时仍可调速或拖动，暂停后能更换段落。

| 定速范围 | 谱面时间 | 提示 |
| --- | --- | --- |
| 先听弦乐，再接钢琴 | 01:16 至 01:32 | 原速约 1.7 秒后弹钢琴，0.75× 时约 2.2 秒 |
| 开场合奏 | 00:00 至约 00:21 | 先弹钢琴，原速约 10.7 秒后弦乐加入 |
| 完整乐章 | 曲首至曲末 | 保留完整的开头钢琴独奏 |

`PracticeRange` 使用内置 Rondo 的 tick，通过现有 `TempoMap` 换算时间。图上每条竖线表示一段时间里的弦乐起音密度，金色标记表示练习提示点。分谱只记住本次打开过的页码和阅读位置，翻页不会定位播放器。点首页的「钢琴分谱」可直接读谱，从演奏台进入时还能操作伴奏。

## 跟随

候选页面使用 `K478AdaptiveFollowSession`：把轨道 4/5 的 `MidiNote` 转成
`score_follow` 的 `Score`，由多假设内核输出位置/速度/置信度。置信度达到
0.5 才启动伴奏；普通匹配带 ±4% 相位修正，重新捕获或大漂移才 seek；
所有声部都沉默的全局休止会 `pauseAt`；拔掉 CoreMIDI 设备会暂停并上报。
播放器使用 `Stopwatch` 单调时钟，单次 tick 步进上限 250 ms。

旧的 `K478MidiFollowSession` 与 `FollowModeController` 保留在包内，作为
回退和对照；它们不参与候选页面，但仍由测试覆盖。多假设内核尚未完成
iPhone + USB 电子琴真机验收，不能据此宣称跟随鲁棒性已通过发布门槛。

## SoundFont

发布产物需要 `assets/soundfonts/k478_violin.sf2` 与
`assets/soundfonts/k478_cello.sf2`；它们分别只包含 bank 0 Program 40
（Violin）和 42（Cello）。制作记录、输入哈希和复验要求见
[`assets/soundfonts/README.md`](assets/soundfonts/README.md)，第三方授权通知
随应用资产位于 `assets/legal/third_party_notices.txt`。

本包使用 `publish_to: none`，不可作为公开 pub 包发布。
