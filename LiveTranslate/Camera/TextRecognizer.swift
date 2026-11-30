import CoreGraphics
import QuartzCore
import Foundation
import os
import Vision

struct RecognizedLine {
    let text: String
    /// 归一化坐标（0~1），原点在左上角，基于竖屏方向的画面
    let box: CGRect
}

/// 用 Vision 做文字识别，带节流；在相机的 video 队列上同步运行。
final class TextRecognizer {
    struct Settings {
        var languages: [String] = []
        var paused = false
        var interval: CFTimeInterval = 0.5
    }

    private let settings = OSAllocatedUnfairLock(initialState: Settings())
    private var lastRun: CFTimeInterval = 0

    var onResult: (([RecognizedLine], CGSize) -> Void)?

    func update(_ change: @escaping @Sendable (inout Settings) -> Void) {
        settings.withLock { change(&$0) }
    }

    /// 只能在同一个串行队列上调用
    func process(_ pixelBuffer: CVPixelBuffer) {
        let current = settings.withLock { $0 }
        guard !current.paused else { return }
        let now = CACurrentMediaTime()
        guard now - lastRun >= current.interval else { return }
        lastRun = now

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate   // 中文 / 日文 / 韩文只有 accurate 模式支持
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = current.languages.count != 1
        if !current.languages.isEmpty {
            request.recognitionLanguages = current.languages
        }

        // 后置摄像头竖屏拿着时，传感器画面需要 .right 方向
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return
        }

        // 已旋转到竖屏的画面尺寸
        let size = CGSize(width: CVPixelBufferGetHeight(pixelBuffer),
                          height: CVPixelBufferGetWidth(pixelBuffer))

        let lines: [RecognizedLine] = (request.results ?? []).compactMap { obs in
            guard let candidate = obs.topCandidates(1).first, candidate.confidence >= 0.3 else { return nil }
            let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.count >= 2 || text.unicodeScalars.contains(where: { $0.value > 0x2E80 }),
                  text.contains(where: { $0.isLetter }) else { return nil }
            let b = obs.boundingBox
            return RecognizedLine(text: text, box: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height))
        }
        onResult?(lines, size)
    }

    /// 当前系统 Vision 支持的识别语言
    static let supportedLanguages: Set<String> = {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return Set((try? request.supportedRecognitionLanguages()) ?? [])
    }()
}
