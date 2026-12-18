import SwiftUI
import KotobaCore

/// Which pane the Settings window shows; set from outside to open a given pane.
@Observable
final class SettingsNavigation {
    var section: SettingsView.Section? = .cats
}

struct SettingsView: View {
    let model: AppModel
    @Bindable var nav: SettingsNavigation

    enum Section: String, CaseIterable, Identifiable {
        case cats = "Mèo", items = "Vật phẩm", display = "Hiển thị", vocab = "Từ vựng",
             quiz = "Đố từ", system = "Hệ thống"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .cats: "pawprint.fill"
            case .items: "shippingbox"
            case .display: "macwindow"
            case .vocab: "character.book.closed.ja"
            case .quiz: "questionmark.bubble"
            case .system: "gearshape"
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            List(Section.allCases, selection: $nav.section) { s in
                Label(s.rawValue, systemImage: s.icon).tag(s)
            }
            .navigationSplitViewColumnWidth(170)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch nav.section ?? .cats {
                    case .cats: PetsPane(model: model)
                    case .items: ItemsView(model: model)
                    case .display: DisplayPane(model: model)
                    case .vocab: VocabPane(model: model)
                    case .quiz: QuizPane(model: model)
                    case .system: SystemPane(model: model)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle((nav.section ?? .cats).rawValue)
        }
    }
}

// MARK: Panes

private struct PetsPane: View {
    let model: AppModel
    /// The cat whose profile is open; nil shows the list.
    @State private var profileID: String?

    private static let interactionNames: [(Interaction, String, String)] = [
        (.greet, "Chào nhau", "Gặp nhau thì ngồi nhìn nhau, kêu meo"),
        (.swapWords, "Đổi từ", "Sau khi chào, hai con đổi bảng từ cho nhau"),
        (.play, "Đùa nghịch", "Vờn nhau rồi đuổi nhau chạy"),
        (.napTogether, "Ngủ chung", "Thấy bạn ngủ thì lại nằm cạnh"),
        (.follow, "Đi theo", "Lẽo đẽo theo sau một con khác"),
    ]

    var body: some View {
        if let skin = SpriteSheet.skins.first(where: { $0.id == profileID }) {
            Button { profileID = nil } label: { Label("Tất cả mèo", systemImage: "chevron.left") }
                .buttonStyle(.link)
            PetProfileView(model: model, skin: skin)
        } else {
            list
        }
    }

    @ViewBuilder private var list: some View {
        let corner = model.displayMode == .corner
        let skins = SpriteSheet.skins
        Text((corner ? "Chế độ ngồi ở góc chỉ hiện một con. Chọn con mèo bạn muốn."
                     : "Mỗi con mèo mang một từ riêng và đổi từ theo nhịp riêng. Không có hai con cùng một từ.")
             + " Bấm vào một con để xem hồ sơ.")
            .foregroundStyle(.secondary)

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
            ForEach(skins) { skin in
                let on = corner ? model.enabledCats.first == skin.id : model.enabledCats.contains(skin.id)
                let isLast = !corner && on && model.enabledCats.filter { id in skins.contains { $0.id == id } }.count <= 1
                PetPreviewCard(skin: skin, selected: on, radio: corner, disabled: isLast,
                               onToggle: {
                                   if corner { model.setOnlyCat(skin.id) } else { model.setCatEnabled(skin.id, !on) }
                               },
                               onOpen: { profileID = skin.id })
            }
        }
        Text("Thêm mèo: bỏ file sprite \"cat-<tên>.png\" vào thư mục Resources của app.")
            .font(.caption).foregroundStyle(.secondary)

        Toggle(isOn: Binding(get: { model.chatterEnabled }, set: { model.setChatterEnabled($0) })) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Mèo nói chuyện")
                Text("Thỉnh thoảng nói một câu trong bong bóng: đói, buồn, vui, được ăn, được vuốt ve…")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }

        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Self.interactionNames, id: \.0) { kind, title, detail in
                    Toggle(isOn: Binding(get: { model.enabledInteractions.contains(kind) },
                                         set: { model.setInteraction(kind, $0) })) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title)
                            Text(detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("Tương tác giữa các con mèo").font(.headline)
        }
        .disabled(corner || model.cats.count < 2)
        if corner || model.cats.count < 2 {
            Text("Cần chế độ đi lại và ít nhất hai con mèo.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct DisplayPane: View {
    let model: AppModel

    var body: some View {
        Picker("Chế độ", selection: Binding(get: { model.displayMode }, set: { model.setDisplayMode($0) })) {
            Text("Ngồi ở góc").tag(DisplayMode.corner)
            Text("Đi dọc mép dưới").tag(DisplayMode.bottomEdge)
            Text("Đi khắp màn hình").tag(DisplayMode.wander)
        }
        .pickerStyle(.radioGroup)

        VStack(alignment: .leading, spacing: 2) {
            Toggle("Quấn chủ", isOn: Binding(get: { model.followCursor }, set: { model.setFollowCursor($0) }))
                .disabled(model.displayMode == .corner)
            Text("Khoảng một nửa số lần, mèo đi về phía con trỏ chuột (vị trí mới nhất) và ngồi cách đó một chút. "
                 + "Chuột ở màn bên cạnh thì mèo đi sang màn đó. Tắt đi thì mèo chỉ đi lang thang ngẫu nhiên.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        VStack(alignment: .leading, spacing: 2) {
            Toggle("Đi qua các màn hình", isOn: Binding(get: { model.crossScreens }, set: { model.setCrossScreens($0) }))
                .disabled(model.displayMode == .corner || NSScreen.screens.count < 2)
            Text("Mèo đi qua cạnh chung sang màn bên cạnh.").font(.caption).foregroundStyle(.secondary)
        }

        VStack(alignment: .leading, spacing: 6) {
            Text("Độ đậm nền thẻ")
            HStack {
                Slider(value: Binding(get: { model.backgroundOpacity }, set: { model.setBackgroundOpacity($0) }),
                       in: 0...0.9)
                    .frame(maxWidth: 320)
                Text("\(Int(model.backgroundOpacity * 100))%").monospacedDigit().foregroundStyle(.secondary)
            }
        }
        Text("Ẩn/hiện nhanh: ⌥J").font(.caption).foregroundStyle(.secondary)
    }
}

private struct VocabPane: View {
    let model: AppModel
    @State private var confirmReset = false

    private static let intervals: [(TimeInterval, String)] = [
        (30, "30 giây"), (60, "1 phút"), (120, "2 phút"), (300, "5 phút"),
    ]
    private static let reveals: [(TimeInterval, String)] = [
        (0, "Không ẩn"), (3, "3 giây"), (5, "5 giây"), (10, "10 giây"), (20, "20 giây"),
    ]
    private static let newPerDay = [5, 10, 20, 30, 50]

    var body: some View {
        Picker("Bộ từ", selection: Binding(get: { model.selectedFileName ?? "" },
                                           set: { model.selectSet($0) })) {
            ForEach(model.sets, id: \.fileName) { set in
                Text("\(set.name) (\(model.knownCount(for: set))/\(set.words.count))").tag(set.fileName)
            }
        }
        .frame(maxWidth: 360)
        .disabled(model.sets.isEmpty)
        ForEach(model.loadErrors, id: \.fileName) { error in
            Label("\(error.fileName): \(error.reason)", systemImage: "exclamationmark.triangle")
                .font(.caption).foregroundStyle(.orange)
        }

        Picker("Mỗi con đổi từ sau", selection: Binding(get: { model.interval }, set: { model.setInterval($0) })) {
            ForEach(Self.intervals, id: \.0) { Text($0.1).tag($0.0) }
        }
        .frame(maxWidth: 360)
        Picker("Thứ tự", selection: Binding(get: { model.order }, set: { model.setOrder($0) })) {
            Text("Ngẫu nhiên").tag(OrderMode.random)
            Text("Theo file").tag(OrderMode.sequential)
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 360)

        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Picker("Ẩn cách đọc và nghĩa trong", selection: Binding(get: { model.revealDelay },
                                                                       set: { model.setRevealDelay($0) })) {
                    ForEach(Self.reveals, id: \.0) { Text($0.1).tag($0.0) }
                }
                .frame(maxWidth: 360)
                Picker("Từ mới mỗi ngày", selection: Binding(get: { model.newPerDay },
                                                             set: { model.setNewPerDay($0) })) {
                    ForEach(Self.newPerDay, id: \.self) { Text("\($0) từ").tag($0) }
                }
                .frame(maxWidth: 360)
                if let set = model.sets.first(where: { $0.fileName == model.selectedFileName }) {
                    TimelineView(.periodic(from: .now, by: 5)) { _ in
                        let s = model.reviewSummary(for: set)
                        HStack(spacing: 14) {
                            summary("Chưa gặp", s.new, .secondary)
                            summary("Đang học", s.learning, .orange)
                            summary("Đã nhớ", s.learnt, .green)
                            summary("Cần ôn", s.due, .pink)
                        }
                    }
                }
                Text("Mèo cầm từ cần ôn trước, không có thì từ bất kỳ. Chỉ chừng ấy từ mới mỗi ngày được xếp lịch ôn. Từ cần ôn rời bảng thì thường bị đố: "
                     + "đúng thì lâu sau mới gặp lại (10 phút → 1 giờ → 1 ngày → 3 ngày → 1 tuần), "
                     + "sai thì vài phút sau hỏi lại (hết giờ không tính là sai). Nhìn chữ, đoán nghĩa trước khi nó hiện; rê chuột vào mèo để xem ngay.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("Ôn tập").font(.headline)
        }

        Toggle("Ẩn từ đã thuộc", isOn: Binding(get: { model.hideKnown }, set: { model.setHideKnown($0) }))
        Toggle("Tự phát âm khi đổi từ", isOn: Binding(get: { model.autoSpeak }, set: { model.setAutoSpeak($0) }))

        HStack {
            Button("Mở thư mục từ vựng…") { model.openFolder() }
            Button("Tải lại bộ từ") { model.reload() }
            Button("Reset tiến độ…", role: .destructive) { confirmReset = true }
                .disabled(model.sets.isEmpty)
        }
        .confirmationDialog("Reset tiến độ bộ \"\(model.setName)\"?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { model.resetCurrentSet() }
        } message: {
            Text("Tất cả từ đã đánh dấu thuộc và tiến độ ôn tập trong bộ này sẽ bị xoá.")
        }
    }

    private func summary(_ title: String, _ count: Int, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(count)").font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(tint)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct QuizPane: View {
    let model: AppModel

    private static let chances: [(Double, String)] = [
        (0.05, "5%"), (0.15, "15%"), (0.3, "30%"), (0.5, "50%"), (1, "Luôn hỏi"),
    ]
    private static let timeouts: [(TimeInterval, String)] = [
        (15, "15 giây"), (30, "30 giây"), (60, "1 phút"), (120, "2 phút"),
    ]

    var body: some View {
        Text("Thỉnh thoảng một con mèo hỏi lại nghĩa của từ vừa hiện. Trả lời đúng thì rớt đồ ăn vào túi; "
             + "bấm vào mèo để cho nó ăn.")
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        Toggle("Mèo đố từ", isOn: Binding(get: { model.quizEnabled }, set: { model.setQuizEnabled($0) }))
        Picker("Tỉ lệ hỏi mỗi lần đổi từ", selection: Binding(get: { model.quizChance },
                                                             set: { model.setQuizChance($0) })) {
            ForEach(Self.chances, id: \.0) { Text($0.1).tag($0.0) }
        }
        .frame(maxWidth: 360)
        .disabled(!model.quizEnabled)
        Picker("Thời gian chờ trả lời", selection: Binding(get: { model.quizTimeout },
                                                          set: { model.setQuizTimeout($0) })) {
            ForEach(Self.timeouts, id: \.0) { Text($0.1).tag($0.0) }
        }
        .frame(maxWidth: 360)
        .disabled(!model.quizEnabled)
        Toggle("Kêu \"tink\" khi mèo bắt đầu hỏi", isOn: Binding(get: { model.quizSound },
                                                                set: { model.setQuizSound($0) }))
            .disabled(!model.quizEnabled)
        GroupBox {
            HStack(spacing: 16) {
                ForEach(FoodCatalog.all) { food in
                    HStack(spacing: 4) {
                        PixelIconView(name: PixelIcon.food(food), fallback: food.emoji)
                        Text("\(food.name) ×\(model.bagCount(food.id))").monospacedDigit()
                    }
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("Túi đồ ăn").font(.headline)
        }
    }
}

private struct SystemPane: View {
    let model: AppModel
    @State private var launchAtLogin = LoginItem.isEnabled

    var body: some View {
        Toggle("Khởi động cùng máy", isOn: Binding(get: { launchAtLogin }, set: {
            LoginItem.set($0)
            launchAtLogin = LoginItem.isEnabled
        }))
        Button("Mở thư mục từ vựng…") { model.openFolder() }
        Text("Phím tắt ẩn/hiện: ⌥J").font(.caption).foregroundStyle(.secondary)
    }
}
