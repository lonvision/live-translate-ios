import Foundation

struct AppLanguage: Identifiable, Hashable {
    /// 翻译框架使用的语言代码
    let id: String
    let name: String
    /// Vision 文字识别使用的语言代码（可能有多个写法，运行时按系统支持过滤）
    let visionCodes: [String]

    var language: Locale.Language { Locale.Language(identifier: id) }

    static let all: [AppLanguage] = [
        .init(id: "zh-Hans", name: "简体中文", visionCodes: ["zh-Hans"]),
        .init(id: "zh-Hant", name: "繁體中文", visionCodes: ["zh-Hant"]),
        .init(id: "en", name: "English 英语", visionCodes: ["en-US"]),
        .init(id: "ja", name: "日本語 日语", visionCodes: ["ja-JP"]),
        .init(id: "ko", name: "한국어 韩语", visionCodes: ["ko-KR"]),
        .init(id: "fr", name: "Français 法语", visionCodes: ["fr-FR"]),
        .init(id: "de", name: "Deutsch 德语", visionCodes: ["de-DE"]),
        .init(id: "es", name: "Español 西班牙语", visionCodes: ["es-ES"]),
        .init(id: "it", name: "Italiano 意大利语", visionCodes: ["it-IT"]),
        .init(id: "pt-BR", name: "Português 葡萄牙语", visionCodes: ["pt-BR"]),
        .init(id: "ru", name: "Русский 俄语", visionCodes: ["ru-RU"]),
        .init(id: "uk", name: "Українська 乌克兰语", visionCodes: ["uk-UA"]),
        .init(id: "th", name: "ไทย 泰语", visionCodes: ["th-TH"]),
        .init(id: "vi", name: "Tiếng Việt 越南语", visionCodes: ["vi-VT", "vi-VN"]),
        .init(id: "ar", name: "العربية 阿拉伯语", visionCodes: ["ar-SA"]),
        .init(id: "tr", name: "Türkçe 土耳其语", visionCodes: ["tr-TR"]),
        .init(id: "id", name: "Bahasa Indonesia 印尼语", visionCodes: ["id-ID"]),
        .init(id: "nl", name: "Nederlands 荷兰语", visionCodes: ["nl-NL"]),
        .init(id: "pl", name: "Polski 波兰语", visionCodes: ["pl-PL"]),
    ]

    static func find(_ id: String?) -> AppLanguage? {
        guard let id else { return nil }
        return all.first { $0.id == id }
    }

    /// 源语言设为“自动”时，交给 Vision 的候选语言（顺序即优先级）
    static let autoVisionCodes = ["zh-Hans", "en-US", "ja-JP", "ko-KR", "fr-FR", "de-DE", "es-ES", "it-IT", "pt-BR", "ru-RU"]

    static var defaultTarget: String {
        let preferred = Locale.preferredLanguages.first ?? "en"
        if preferred.hasPrefix("zh-Hant") || preferred.hasPrefix("zh-TW") || preferred.hasPrefix("zh-HK") { return "zh-Hant" }
        if preferred.hasPrefix("zh") { return "zh-Hans" }
        return "en"
    }
}
