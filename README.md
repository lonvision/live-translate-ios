# 拍译（LiveTranslate）

打开相机，实时识别镜头里的文字并把译文直接盖在原文位置上。iOS 18+，SwiftUI。

- **文字识别**：Apple Vision（`VNRecognizeTextRequest`，accurate 模式，每 0.5 秒一次）
- **翻译**：Apple Translation 框架，**离线、免费、无需 API Key**。第一次用某个语言对时系统会弹窗下载语言包（也可在 设置 → App → 翻译 → 已下载的语言 里提前下载）
- 源语言可选「自动检测」，支持中/英/日/韩/法/德/西/意/葡/俄等
- 底部按钮：手电筒、原文/译文切换、**定格**（暂停画面慢慢看）、译文列表（可选中、一键复制全部）
- 点画面任意位置对焦

> 翻译框架在模拟器上不可用，请用真机测试。

## 目录

```
project.yml                  XcodeGen 工程描述
.github/workflows/build.yml  云端编译未签名 IPA
LiveTranslate/
  App/          入口
  Camera/       相机会话、预览、Vision 文字识别
  Translation/  语言列表、识别→翻译流水线（LiveTranslator）
  Views/        主界面、叠加层、语言栏、控制栏、列表
```

## 编译与安装（不需要 Mac）

1. 推到 GitHub 仓库（建议 Public，macOS 编译免费）。
2. Actions → **Build unsigned IPA** → Run workflow（或推送 `v*` 标签），约 5–10 分钟。
3. 在运行页底部 Artifacts 下载 `LiveTranslate-ipa`，解压得到 `LiveTranslate.ipa`。
4. 用 Sideloadly / AltStore / SideStore 自签安装到 iPhone（系统需 iOS 18 及以上）。
