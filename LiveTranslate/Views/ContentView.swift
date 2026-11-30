import SwiftUI
import Translation

struct ContentView: View {
    @StateObject private var translator = LiveTranslator()
    @Environment(\.scenePhase) private var scenePhase
    @State private var cameraAllowed: Bool?
    @State private var showOriginal = false
    @State private var showList = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if cameraAllowed == true {
                GeometryReader { _ in
                    ZStack {
                        CameraPreview(session: translator.camera.session, frozen: translator.frozen) { point in
                            translator.camera.focus(at: point)
                        }
                        TranslationOverlay(items: translator.items,
                                           imageSize: translator.imageSize,
                                           showOriginal: showOriginal)
                    }
                }
                .ignoresSafeArea()
            } else if cameraAllowed == false {
                PermissionView()
            }

            VStack(spacing: 0) {
                LanguageBar(translator: translator)
                if let message = translator.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .padding(8)
                        .background(.red.opacity(0.8), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.top, 8)
                } else if !translator.sourceRecognizable {
                    Text("当前系统不支持识别该源语言的文字")
                        .font(.footnote)
                        .padding(8)
                        .background(.orange.opacity(0.8), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.top, 8)
                }
                Spacer()
                ControlBar(translator: translator, showOriginal: $showOriginal, showList: $showList)
            }
        }
        .translationTask(translator.configuration) { session in
            await translator.runTranslation(session: session)
        }
        .task {
            let allowed = await CameraService.requestAccess()
            cameraAllowed = allowed
            if allowed { translator.start() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard cameraAllowed == true else { return }
            if phase == .active { translator.start() } else if phase == .background { translator.stop() }
        }
        .sheet(isPresented: $showList) {
            TranslationListView(items: translator.items)
                .presentationDetents([.medium, .large])
        }
        .statusBarHidden()
    }
}

// MARK: - 叠加译文

struct TranslationOverlay: View {
    let items: [OverlayItem]
    let imageSize: CGSize
    let showOriginal: Bool

    var body: some View {
        GeometryReader { geo in
            let mapper = AspectFillMapper(image: imageSize, view: geo.size)
            ForEach(items) { item in
                let rect = mapper.rect(for: item.box)
                if rect.width > 4, rect.height > 4 {
                    label(for: item, rect: rect)
                        .frame(width: max(rect.width, 40), height: max(rect.height, 16), alignment: .leading)
                        .position(x: rect.midX + max(0, 40 - rect.width) / 2, y: rect.midY)
                }
            }
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.15), value: items.map(\.translated))
    }

    @ViewBuilder
    private func label(for item: OverlayItem, rect: CGRect) -> some View {
        let text = showOriginal ? item.source : (item.translated ?? item.source)
        let pending = item.translated == nil && !showOriginal
        Text(text)
            .font(.system(size: max(10, rect.height * 0.8), weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .foregroundStyle(pending ? Color.white.opacity(0.55) : Color.black)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(pending ? Color.black.opacity(0.35) : Color.white.opacity(0.92))
            )
    }
}

/// 把识别框（相对竖屏画面的 0~1 坐标）映射到 aspectFill 预览上的点坐标
struct AspectFillMapper {
    let image: CGSize
    let view: CGSize

    func rect(for box: CGRect) -> CGRect {
        guard image.width > 0, image.height > 0 else { return .zero }
        let scale = max(view.width / image.width, view.height / image.height)
        let w = image.width * scale
        let h = image.height * scale
        let ox = (view.width - w) / 2
        let oy = (view.height - h) / 2
        return CGRect(x: ox + box.minX * w, y: oy + box.minY * h,
                      width: box.width * w, height: box.height * h)
    }
}

// MARK: - 顶部语言选择

struct LanguageBar: View {
    @ObservedObject var translator: LiveTranslator

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                Picker("源语言", selection: $translator.sourceID) {
                    Text("自动检测").tag(String?.none)
                    ForEach(AppLanguage.all.filter { $0.id != translator.targetID }) { lang in
                        Text(lang.name).tag(String?.some(lang.id))
                    }
                }
            } label: {
                pill(AppLanguage.find(translator.sourceID)?.name ?? "自动检测")
            }

            Button {
                translator.swapLanguages()
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.headline)
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .disabled(translator.sourceID == nil)

            Menu {
                Picker("目标语言", selection: $translator.targetID) {
                    ForEach(AppLanguage.all.filter { $0.id != translator.sourceID }) { lang in
                        Text(lang.name).tag(lang.id)
                    }
                }
            } label: {
                pill(AppLanguage.find(translator.targetID)?.name ?? translator.targetID)
            }
        }
        .foregroundStyle(.white)
        .padding(.top, 8)
        .padding(.horizontal)
    }

    private func pill(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
    }
}

// MARK: - 底部控制

struct ControlBar: View {
    @ObservedObject var translator: LiveTranslator
    @Binding var showOriginal: Bool
    @Binding var showList: Bool

    var body: some View {
        HStack {
            roundButton(translator.torchOn ? "flashlight.on.fill" : "flashlight.off.fill",
                        label: "手电筒", active: translator.torchOn) {
                translator.torchOn.toggle()
            }
            Spacer()
            roundButton(showOriginal ? "eye.fill" : "eye",
                        label: showOriginal ? "原文" : "译文", active: showOriginal) {
                showOriginal.toggle()
            }
            Spacer()
            Button {
                translator.frozen.toggle()
            } label: {
                Image(systemName: translator.frozen ? "play.fill" : "pause.fill")
                    .font(.title)
                    .foregroundStyle(.black)
                    .frame(width: 72, height: 72)
                    .background(Circle().fill(.white))
                    .overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 4).padding(-6))
            }
            .accessibilityLabel(translator.frozen ? "继续" : "定格")
            Spacer()
            roundButton("list.bullet", label: "列表", active: false) {
                showList = true
            }
            Spacer()
            Text(translator.frozen ? "已定格" : "实时")
                .font(.caption.weight(.bold))
                .foregroundStyle(translator.frozen ? .yellow : .green)
                .frame(width: 52)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }

    private func roundButton(_ icon: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(active ? .yellow : .white)
                .frame(width: 52, height: 52)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel(label)
    }
}

// MARK: - 译文列表

struct TranslationListView: View {
    let items: [OverlayItem]
    @Environment(\.dismiss) private var dismiss

    private var sorted: [OverlayItem] {
        items.sorted { a, b in
            abs(a.box.minY - b.box.minY) > 0.01 ? a.box.minY < b.box.minY : a.box.minX < b.box.minX
        }
    }

    var body: some View {
        NavigationStack {
            List(sorted) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.translated ?? "翻译中…")
                        .font(.body.weight(.medium))
                        .textSelection(.enabled)
                    Text(item.source)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .overlay {
                if items.isEmpty {
                    ContentUnavailableView("没有识别到文字", systemImage: "text.viewfinder",
                                           description: Text("把镜头对准文字，或先点暂停定格画面"))
                }
            }
            .navigationTitle("译文")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("复制全部") {
                        UIPasteboard.general.string = sorted.map { $0.translated ?? $0.source }.joined(separator: "\n")
                    }
                    .disabled(items.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 无相机权限

struct PermissionView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill").font(.system(size: 48))
            Text("需要相机权限才能实时翻译").font(.headline)
            Button("打开设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .foregroundStyle(.white)
    }
}
