import SwiftUI

// MARK: - Theme

enum Theme {
    private static func ui(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    private static func adaptive(dark: UInt32, light: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }

    static let lime = Color(ui(0xB9F45A))
    static let gray = Color(ui(0x777F7A))
    static let background = adaptive(dark: 0x111916, light: 0xF4F4EF)
    static let card = adaptive(dark: 0x183E32, light: 0xFFFFFF)
    static let text = adaptive(dark: 0xF4F4EF, light: 0x111916)
    // لون الزر/التمييز: ليموني في الداكن، أخضر عميق في الفاتح
    static let accent = adaptive(dark: 0xB9F45A, light: 0x183E32)
    static let onAccent = adaptive(dark: 0x111916, light: 0xF4F4EF)
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: - Models

enum Prayer: String, CaseIterable, Identifiable {
    case fajr, dhuhr, asr, maghrib, isha
    var id: String { rawValue }

    var name: String {
        switch self {
        case .fajr: return "الفجر"
        case .dhuhr: return "الظهر"
        case .asr: return "العصر"
        case .maghrib: return "المغرب"
        case .isha: return "العشاء"
        }
    }
    var icon: String {
        switch self {
        case .fajr: return "sunrise.fill"
        case .dhuhr: return "sun.max.fill"
        case .asr: return "sun.min.fill"
        case .maghrib: return "sunset.fill"
        case .isha: return "moon.stars.fill"
        }
    }
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "تلقائي"
        case .light: return "فاتح"
        case .dark: return "داكن"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Store (التخزين المحلي + نظام النقاط)

final class AppStore: ObservableObject {
    struct Persisted: Codable {
        var prayers: [String: [String]] = [:]   // اليوم -> الصلوات المؤكدة
        var awards: [String: Int] = [:]         // مفتاح المكافأة -> النقاط (يمنع التكرار)
        var appearance: String = Appearance.system.rawValue
    }

    @Published private(set) var data = Persisted()
    private static let storageKey = "dinwdunya.v1"

    init() {
        if let raw = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(Persisted.self, from: raw) {
            data = decoded
        }
    }

    private func save() {
        if let raw = try? JSONEncoder().encode(data) {
            UserDefaults.standard.set(raw, forKey: Self.storageKey)
        }
    }

    // MARK: التاريخ
    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private var dayKey: String { Self.dayFormatter.string(from: Date()) }

    // MARK: الصلوات
    func isDone(_ prayer: Prayer) -> Bool {
        (data.prayers[dayKey] ?? []).contains(prayer.rawValue)
    }
    var doneCount: Int { (data.prayers[dayKey] ?? []).count }

    func togglePrayer(_ prayer: Prayer) {
        var set = Set(data.prayers[dayKey] ?? [])
        if set.contains(prayer.rawValue) {
            // تصحيح السجل: لا يُخصم شيء، ولا تتكرر المكافأة عند التأكيد مرة ثانية
            set.remove(prayer.rawValue)
        } else {
            set.insert(prayer.rawValue)
            award("prayer-\(dayKey)-\(prayer.rawValue)", xp: 50)
            if set.count == Prayer.allCases.count {
                award("all-prayers-\(dayKey)", xp: 150)
            }
        }
        data.prayers[dayKey] = Array(set)
        save()
    }

    // MARK: النقاط
    private func award(_ key: String, xp: Int) {
        if data.awards[key] == nil { data.awards[key] = xp }
    }
    var totalXP: Int { data.awards.values.reduce(0, +) }
    var level: Int { totalXP / 500 + 1 }
    var levelProgress: Double { Double(totalXP % 500) / 500 }

    // MARK: المظهر
    var appearance: Appearance {
        get { Appearance(rawValue: data.appearance) ?? .system }
        set { data.appearance = newValue.rawValue; save(); objectWillChange.send() }
    }
}

// MARK: - App

@main
struct DinWDunyaApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
                .preferredColorScheme(store.appearance.scheme)
                .tint(Theme.accent)
        }
    }
}

// MARK: - Root + Navigation

enum Tab: Hashable { case home, prayers, exercises, health, achievements }

struct RootView: View {
    @State private var tab: Tab = .home

    var body: some View {
        TabView(selection: $tab) {
            HomeView(selectTab: { tab = $0 })
                .tabItem { Label("الرئيسية", systemImage: "house.fill") }
                .tag(Tab.home)
            PrayersView()
                .tabItem { Label("الصلاة", systemImage: "moon.stars.fill") }
                .tag(Tab.prayers)
            ComingSoonView(title: "التمارين", icon: "figure.run",
                           note: "مخطط التمارين وربطها بالصلوات قيد التطوير.")
                .tabItem { Label("التمارين", systemImage: "figure.run") }
                .tag(Tab.exercises)
            ComingSoonView(title: "صحتي", icon: "scalemass.fill",
                           note: "متابعة الوزن الشهرية قيد التطوير.")
                .tabItem { Label("صحتي", systemImage: "heart.fill") }
                .tag(Tab.health)
            ComingSoonView(title: "إنجازاتي", icon: "trophy.fill",
                           note: "الشارات والمستويات التفصيلية قيد التطوير.")
                .tabItem { Label("إنجازاتي", systemImage: "trophy.fill") }
                .tag(Tab.achievements)
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject var store: AppStore
    var selectTab: (Tab) -> Void
    @State private var showSettings = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    header
                    nextPrayerCard
                    progressCard
                    xpCard
                    exerciseCard
                    HStack(spacing: 12) {
                        quickLink("صحتي", icon: "heart.fill", tab: .health)
                        quickLink("إنجازاتي", icon: "trophy.fill", tab: .achievements)
                    }
                    Text("صلاتك موعدك، وحركتك عادتك.")
                        .font(.footnote)
                        .foregroundStyle(Theme.gray)
                        .padding(.top, 8)
                }
                .padding()
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("السلام عليكم")
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .foregroundStyle(Theme.text)
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.subheadline)
                    .foregroundStyle(Theme.gray)
            }
            Spacer()
            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.text)
                    .frame(width: 44, height: 44)
                    .background(Theme.card, in: Circle())
            }
        }
    }

    private var nextPrayerCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Label("الصلاة القادمة", systemImage: "clock.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.lime)
                Text("أوقات الصلاة غير متاحة بعد")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.text)
                Text("سيتم حساب الأوقات حسب موقعك في المرحلة القادمة (أم القرى افتراضياً).")
                    .font(.footnote)
                    .foregroundStyle(Theme.text.opacity(0.7))
            }
        }
    }

    private var progressCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("صلوات اليوم")
                        .font(.headline)
                    Spacer()
                    Text("\(store.doneCount) / 5")
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(Theme.lime)
                }
                .foregroundStyle(Theme.text)

                HStack(spacing: 10) {
                    ForEach(Prayer.allCases) { prayer in
                        let done = store.isDone(prayer)
                        VStack(spacing: 6) {
                            Image(systemName: done ? "checkmark.circle.fill" : prayer.icon)
                                .font(.title3)
                                .foregroundStyle(done ? Theme.lime : Theme.text.opacity(0.6))
                            Text(prayer.name)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.text.opacity(done ? 1 : 0.6))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var xpCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("المستوى \(store.level)")
                            .font(.system(.title2, design: .rounded).weight(.heavy))
                        Text("\(store.totalXP) نقطة")
                            .font(.subheadline)
                            .opacity(0.7)
                    }
                    Spacer()
                    Image(systemName: "bolt.fill")
                        .font(.title)
                        .foregroundStyle(Theme.lime)
                }
                ProgressView(value: store.levelProgress)
                    .tint(Theme.lime)
            }
            .foregroundStyle(Theme.text)
        }
    }

    private var exerciseCard: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("تمارين اليوم")
                        .font(.headline)
                    Text("قريباً: اربط تمرينك بكل صلاة")
                        .font(.footnote)
                        .opacity(0.7)
                }
                Spacer()
                Image(systemName: "figure.run")
                    .font(.title)
                    .foregroundStyle(Theme.lime)
            }
            .foregroundStyle(Theme.text)
        }
    }

    private func quickLink(_ title: String, icon: String, tab: Tab) -> some View {
        Button { selectTab(tab) } label: {
            Card {
                HStack {
                    Image(systemName: icon).foregroundStyle(Theme.lime)
                    Text(title).font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                    Spacer()
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Prayers

struct PrayersView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    Text("الصلاة")
                        .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text("أوقات الصلاة غير متاحة بعد. يمكنك تأكيد صلاتك يدوياً الآن.")
                        .font(.footnote)
                        .foregroundStyle(Theme.gray)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    ForEach(Prayer.allCases) { prayer in
                        row(prayer)
                    }
                }
                .padding()
            }
        }
    }

    private func row(_ prayer: Prayer) -> some View {
        let done = store.isDone(prayer)
        return Button {
            withAnimation(.spring(response: 0.3)) { store.togglePrayer(prayer) }
        } label: {
            Card {
                HStack(spacing: 14) {
                    Image(systemName: prayer.icon)
                        .font(.title2)
                        .foregroundStyle(Theme.lime)
                        .frame(width: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(prayer.name)
                            .font(.headline)
                        Text("الوقت: غير متاح")
                            .font(.caption)
                            .opacity(0.6)
                    }
                    Spacer()
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.title)
                        .foregroundStyle(done ? Theme.lime : Theme.text.opacity(0.4))
                }
                .foregroundStyle(Theme.text)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Placeholder

struct ComingSoonView: View {
    let title: String
    let icon: String
    let note: String

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 54))
                    .foregroundStyle(Theme.lime)
                Text(title)
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .foregroundStyle(Theme.text)
                Text(note)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.gray)
                    .padding(.horizontal, 32)
            }
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("المظهر") {
                    Picker("المظهر", selection: Binding(
                        get: { store.appearance },
                        set: { store.appearance = $0 }
                    )) {
                        ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("قيد التطوير") {
                    Label("طريقة حساب الصلاة والموقع", systemImage: "location")
                    Label("تذكيرات التمارين", systemImage: "bell")
                }
                .foregroundStyle(.secondary)
                Section("الخصوصية") {
                    Text("بياناتك محفوظة على جوالك فقط. لا يوجد تسجيل حساب.")
                        .font(.footnote)
                }
            }
            .navigationTitle("الإعدادات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}
