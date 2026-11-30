import CoreGraphics
import Foundation
import SwiftUI
import Translation

struct OverlayItem: Identifiable {
    let id: Int
    let source: String
    /// nil 表示还在翻译中
    let translated: String?
    let box: CGRect
}

/// 串起相机 → 文字识别 → 系统离线翻译，向界面发布要叠加显示的译文。
@MainActor
final class LiveTranslator: ObservableObject {
    @Published private(set) var items: [OverlayItem] = []
    @Published private(set) var imageSize: CGSize = .zero
    @Published private(set) var errorMessage: String?
    @Published var configuration: TranslationSession.Configuration?

    @Published var sourceID: String? {   // nil = 自动检测
        didSet { languagesChanged() }
    }
    @Published var targetID: String {
        didSet { languagesChanged() }
    }
    @Published var frozen = false {
        didSet { recognizer.update { [frozen] in $0.paused = frozen } }
    }
    @Published var torchOn = false {
        didSet { camera.setTorch(torchOn) }
    }

    let camera = CameraService()
    private let recognizer = TextRecognizer()

    private var cache: [String: String] = [:]
    private var inFlight: Set<String> = []
    private var lastLines: [RecognizedLine] = []
    private var queue: AsyncStream<String>.Continuation?

    private static let sourceKey = "sourceLanguage"
    private static let targetKey = "targetLanguage"

    init() {
        let defaults = UserDefaults.standard
        let savedSource = defaults.string(forKey: Self.sourceKey)
        sourceID = savedSource == "auto" ? nil : (AppLanguage.find(savedSource)?.id ?? "en")
        targetID = AppLanguage.find(defaults.string(forKey: Self.targetKey))?.id ?? AppLanguage.defaultTarget
        if sourceID == targetID { sourceID = targetID == "en" ? "zh-Hans" : "en" }

        recognizer.onResult = { [weak self] lines, size in
            Task { @MainActor in self?.handle(lines: lines, size: size) }
        }
        let recognizer = self.recognizer
        camera.onFrame = { recognizer.process($0) }

        applyVisionLanguages()
        configuration = makeConfiguration()
    }

    func start() { camera.start() }
    func stop() {
        torchOn = false
        camera.stop()
    }

    func swapLanguages() {
        guard let source = sourceID else { return }
        let target = targetID
        targetID = source
        sourceID = target
    }

    // MARK: - 语言

    private func languagesChanged() {
        UserDefaults.standard.set(sourceID ?? "auto", forKey: Self.sourceKey)
        UserDefaults.standard.set(targetID, forKey: Self.targetKey)
        cache.removeAll()
        inFlight.removeAll()
        items = []
        errorMessage = nil
        applyVisionLanguages()
        // 换一个新的配置，translationTask 会取消旧任务、用新语言重新开始
        configuration = makeConfiguration()
    }

    private func makeConfiguration() -> TranslationSession.Configuration {
        TranslationSession.Configuration(
            source: AppLanguage.find(sourceID)?.language,
            target: Locale.Language(identifier: targetID)
        )
    }

    private func applyVisionLanguages() {
        let supported = TextRecognizer.supportedLanguages
        let codes: [String]
        if let source = AppLanguage.find(sourceID) {
            codes = source.visionCodes.filter { supported.contains($0) }
        } else {
            codes = AppLanguage.autoVisionCodes.filter { supported.contains($0) }
        }
        recognizer.update { $0.languages = codes }
    }

    var sourceRecognizable: Bool {
        guard let source = AppLanguage.find(sourceID) else { return true }
        return source.visionCodes.contains { TextRecognizer.supportedLanguages.contains($0) }
    }

    // MARK: - 识别结果

    private func handle(lines: [RecognizedLine], size: CGSize) {
        guard !frozen else { return }
        imageSize = size
        lastLines = lines
        for line in lines where cache[line.text] == nil && !inFlight.contains(line.text) {
            inFlight.insert(line.text)
            queue?.yield(line.text)
        }
        rebuildItems()
    }

    private func rebuildItems() {
        items = lastLines.enumerated().map { index, line in
            OverlayItem(id: index, source: line.text, translated: cache[line.text], box: line.box)
        }
    }

    // MARK: - 翻译（在 .translationTask 里长期运行）

    func runTranslation(session: TranslationSession) async {
        let (stream, continuation) = AsyncStream.makeStream(of: String.self, bufferingPolicy: .bufferingNewest(60))
        queue?.finish()
        queue = continuation
        inFlight.removeAll()
        defer { continuation.finish() }

        // 首次使用某个语言对时，系统会弹窗提示下载离线语言包
        do {
            try await session.prepareTranslation()
            errorMessage = nil
        } catch {
            if Task.isCancelled { return }
            errorMessage = "语言包未就绪：\(error.localizedDescription)"
        }

        // 屏幕上已有、但还没译文的行重新排队
        for line in lastLines where cache[line.text] == nil {
            inFlight.insert(line.text)
            continuation.yield(line.text)
        }

        for await text in stream {
            if Task.isCancelled { break }
            // 已经不在画面中的文字就跳过，避免排队积压
            guard lastLines.contains(where: { $0.text == text }) || frozen else {
                inFlight.remove(text)
                continue
            }
            do {
                let response = try await session.translate(text)
                cache[text] = response.targetText
                errorMessage = nil
            } catch {
                if Task.isCancelled { break }
                // 多半是这一行已经是目标语言或无法识别语言，直接显示原文
                cache[text] = text
            }
            inFlight.remove(text)
            if cache.count > 2000 { cache.removeAll() }
            rebuildItems()
        }
    }
}
