import SwiftUI

enum DW {
    static let bg = Color(red: 4/255, green: 7/255, blue: 14/255)
    static let s1 = Color(red: 11/255, green: 17/255, blue: 28/255)
    static let s2 = Color(red: 19/255, green: 27/255, blue: 42/255)
    static let tx2 = Color.white.opacity(0.72), tx3 = Color.white.opacity(0.46)
    static let am = Color(red: 1, green: 172/255, blue: 45/255)
    static let onAm = Color(red: 23/255, green: 16/255, blue: 9/255)
    static let red = Color(red: 229/255, green: 32/255, blue: 46/255)
}

extension Font {
    /// خطّ Cairo (متغيّر الوزن) — مسجّل بـ UIAppFonts
    static func cairo(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font { .custom("Cairo", size: size).weight(w) }
}

/// صورة من سيرفرنا مع بديل أنيق لو ما وصلت
struct Img: View {
    let url: URL?; var mode: ContentMode = .fill
    var body: some View {
        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { ph in
            switch ph {
            case .success(let i): i.resizable().aspectRatio(contentMode: mode)
            default: Rectangle().fill(DW.s2)
            }
        }
    }
}

struct PosterCard: View {
    let item: Item; var progress: Double? = nil; var sub: String? = nil; var width: CGFloat? = 112
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .topLeading) {
                Color.clear.aspectRatio(2/3, contentMode: .fit)
                    .overlay(Img(url: Api.img(item.poster)))
                    .overlay(alignment: .center) { if item.poster.isEmpty { Text(item.title).font(.cairo(12)).foregroundStyle(DW.tx3).padding(6) } }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                if item.isSeries {
                    Text("مسلسل").font(.cairo(10, .bold)).foregroundStyle(DW.am).padding(.horizontal, 6).padding(.vertical, 1)
                        .background(DW.bg.opacity(0.8), in: RoundedRectangle(cornerRadius: 6)).padding(6)
                }
            }
            .overlay(alignment: .bottom) {
                if let p = progress {
                    GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(.white.opacity(0.25)); Capsule().fill(DW.am).frame(width: g.size.width * max(0.03, min(1, p))) } }
                        .frame(height: 4).padding(8).environment(\.layoutDirection, .leftToRight)
                }
            }
            Text(item.title).font(.cairo(12.5, .semibold)).foregroundStyle(.white).lineLimit(1)
            if let s = sub { Text(s).font(.cairo(11)).foregroundStyle(DW.tx3).lineLimit(1) }
        }
        .frame(width: width)
    }
}

struct CatCard: View {
    let cat: Cat
    var brand: Color { Color(hex: cat.brand) ?? DW.s2 }
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            brand
            Img(url: Api.img(cat.art, "w500"))
            LinearGradient(colors: [.clear, DW.bg.opacity(0.95)], startPoint: .center, endPoint: .bottom)
            Text(cat.label).font(.cairo(15, .heavy)).foregroundStyle(.white).lineLimit(1).padding(12)
        }
        .frame(width: 200, height: 112).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct SectionHeader: View {
    let title: String; var action: String? = nil; var onAction: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title).font(.cairo(18, .heavy)).foregroundStyle(.white).lineLimit(1)
            Spacer()
            if let a = action, let f = onAction { Button(a, action: f).font(.cairo(13, .bold)).foregroundStyle(DW.am) }
        }
        .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 8)
    }
}

struct ItemRowView: View {
    let title: String; let items: [Item]; var allDest: Dest? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.cairo(18, .heavy)).foregroundStyle(.white).lineLimit(1)
                Spacer()
                if let d = allDest { NavigationLink(value: d) { Text("عرض الكلّ").font(.cairo(13, .bold)).foregroundStyle(DW.am) } }
            }.padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(items) { it in NavigationLink(value: Dest.item(it)) { PosterCard(item: it) }.buttonStyle(.plain) }
                }.padding(.horizontal, 16)
            }
        }
    }
}

struct CatRowView: View {
    let title: String; let cats: [Cat]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: title)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(cats) { c in NavigationLink(value: Dest.grid(id: c.id, kind: c.kind, label: c.label)) { CatCard(cat: c) }.buttonStyle(.plain) }
                }.padding(.horizontal, 16)
            }
        }
    }
}

struct ChipView: View {
    let title: String; let on: Bool; let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.cairo(13.5, .bold)).lineLimit(1).padding(.horizontal, 16).padding(.vertical, 7)
                .foregroundStyle(on ? DW.onAm : DW.tx2).background(on ? DW.am : DW.s2, in: Capsule())
        }.buttonStyle(.plain)
    }
}

/// تحميل بحالات (جارٍ/خطأ/جاهز) مع إعادة المحاولة
struct Loader<T, C: View>: View {
    let load: () async throws -> T
    @ViewBuilder let content: (T) -> C
    @State private var value: T?
    @State private var failed = false
    var body: some View {
        Group {
            if let v = value { content(v) }
            else if failed {
                VStack(spacing: 10) {
                    Text("تعذّر الاتّصال بسيرفر دورلي").font(.cairo(15)).foregroundStyle(DW.tx2)
                    Text("تأكّد من الإنترنت وجرّب مرّة ثانية").font(.cairo(13)).foregroundStyle(DW.tx3)
                    Button("إعادة المحاولة") { Task { await run() } }.font(.cairo(14, .bold)).buttonStyle(.borderedProminent).tint(DW.am).foregroundStyle(DW.onAm)
                }.frame(maxWidth: .infinity).padding(.top, 80)
            } else { ProgressView().tint(DW.am).frame(maxWidth: .infinity).padding(.top, 80) }
        }
        .task { if value == nil { await run() } }
    }
    private func run() async {
        failed = false
        do { value = try await load() } catch { failed = true }
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces); if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
