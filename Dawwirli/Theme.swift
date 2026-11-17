import SwiftUI

enum DW {
    // هويّة الموقع الجديدة (رمّانيّ): نفس متغيّرات :root بالموقع
    static let bg = Color(hex: 0x121011)
    static let s1 = Color(hex: 0x1C1819)
    static let s2 = Color(hex: 0x262122)
    static let line = Color(hex: 0x2E2829)
    static let tx = Color(hex: 0xF3ECE2)
    static let tx2 = Color(hex: 0xA89F98), tx3 = Color(hex: 0x857C76)
    /// اللون الرئيسيّ (كان برتقاليّ؛ الاسم باقٍ حتى ما نغيّر كلّ الشاشات)
    static let am = Color(hex: 0xE2445C)
    static let am2 = Color(hex: 0xF06A7E)
    static let amDeep = Color(hex: 0xA22743)
    static let onAm = Color(hex: 0xFFF5F2)
    static let red = Color(hex: 0xFF5A5F)
    static let green = Color(hex: 0x3DDC84)
    static let accGrad = LinearGradient(colors: [Color(hex: 0xF06A7E), Color(hex: 0xE2445C), Color(hex: 0xC93652)], startPoint: .topLeading, endPoint: .bottomTrailing)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

extension Font {
    /// خطّ الموقع: IBM Plex Sans Arabic (٤ أوزان مسجّلة بـ UIAppFonts). الاسم «cairo» باقٍ كاسم مستعار.
    static func cairo(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font { .custom(DWFont.name(w), size: size) }
}

enum DWFont {
    static func name(_ w: Font.Weight) -> String {
        switch w {
        case .heavy, .black, .bold: return "IBMPlexSansArabic-Bold"
        case .semibold: return "IBMPlexSansArabic-SemiBold"
        case .medium: return "IBMPlexSansArabic-Medium"
        default: return "IBMPlexSansArabic-Regular"
        }
    }
    static func ui(_ size: CGFloat, bold: Bool = true) -> UIFont {
        UIFont(name: bold ? "IBMPlexSansArabic-Bold" : "IBMPlexSansArabic-Regular", size: size) ?? (bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size))
    }
}

/// لوغو دورلي الجديد (نفس svg.mk بالموقع، مربّع ٤٨) — أربع قطع منفصلة حتى نحرّكها بالترحيب
struct DWPoly: Shape {
    let pts: [CGPoint]
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = min(r.width, r.height) / 48
        let ox = r.midX - 24 * s, oy = r.midY - 24 * s
        for (i, q) in pts.enumerated() {
            let c = CGPoint(x: ox + q.x * s, y: oy + q.y * s)
            if i == 0 { p.move(to: c) } else { p.addLine(to: c) }
        }
        p.closeSubpath()
        return p
    }
    static let cap = DWPoly(pts: [CGPoint(x: 21, y: 5), CGPoint(x: 31, y: 5), CGPoint(x: 31, y: 14), CGPoint(x: 16, y: 14)])
    static let foot = DWPoly(pts: [CGPoint(x: 31, y: 33), CGPoint(x: 40, y: 33), CGPoint(x: 40, y: 43), CGPoint(x: 5, y: 43), CGPoint(x: 11, y: 33)])
    static let bar = DWPoly(pts: [CGPoint(x: 30, y: 5), CGPoint(x: 40, y: 5), CGPoint(x: 40, y: 43), CGPoint(x: 30, y: 43)])
    static let gem = DWPoly(pts: [CGPoint(x: 19, y: 16.5), CGPoint(x: 25.5, y: 23), CGPoint(x: 19, y: 29.5), CGPoint(x: 12.5, y: 23)])
}

struct DWMark: View {
    /// ٠…١ لكلّ قطعة (للترحيب)؛ الافتراضي = اللوغو كامل
    var cap: Double = 1, foot: Double = 1, bar: Double = 1, gem: Double = 1
    var body: some View {
        GeometryReader { g in
            let u = min(g.size.width, g.size.height) / 48
            ZStack {
                DWPoly.cap.fill(Color(hex: 0xB8304B))
                    .offset(x: (1 - cap) * 14 * u).opacity(cap)
                DWPoly.foot.fill(LinearGradient(colors: [Color(hex: 0xC93652), Color(hex: 0x9C2441)], startPoint: .leading, endPoint: .trailing))
                    .offset(x: -(1 - foot) * 18 * u).opacity(foot)
                DWPoly.bar.fill(LinearGradient(stops: [.init(color: Color(hex: 0xFF8D9E), location: 0), .init(color: Color(hex: 0xE2445C), location: 0.5), .init(color: Color(hex: 0xA22743), location: 1)], startPoint: .top, endPoint: .bottom))
                    .offset(y: -(1 - bar) * 30 * u).opacity(bar)
                DWPoly.gem.fill(LinearGradient(colors: [Color(hex: 0xFFF8F0), Color(hex: 0xE4CDB6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .scaleEffect(0.2 + 0.8 * gem).rotationEffect(.degrees((1 - gem) * 90)).opacity(gem)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// كاش الصور: بالذاكرة (ترجع فورًا عند التمرير والرجوع) + على القرص (تفتح بلا تنزيل بالمرّة الجاية)
final class ImgCache {
    static let shared = ImgCache()
    private let mem = NSCache<NSURL, UIImage>()
    private let cache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 400 << 20)
    private let session: URLSession
    private init() {
        mem.totalCostLimit = 140 << 20
        let c = URLSessionConfiguration.default
        c.urlCache = cache
        c.requestCachePolicy = .returnCacheDataElseLoad
        c.httpMaximumConnectionsPerHost = 10
        c.timeoutIntervalForRequest = 20
        c.httpAdditionalHeaders = ["User-Agent": "Dawwirli-iOS/1.8"]
        session = URLSession(configuration: c)
    }
    func cached(_ u: URL) -> UIImage? { mem.object(forKey: u as NSURL) }
    func load(_ u: URL) async -> UIImage? {
        if let i = cached(u) { return i }
        guard let r = try? await session.data(from: u), let raw = UIImage(data: r.0) else { return nil }
        // فكّ الضغط خارج الخيط الرئيسيّ حتى التمرير يبقى ناعم
        let img = await raw.byPreparingForDisplay() ?? raw
        mem.setObject(img, forKey: u as NSURL, cost: Int(img.size.width * img.size.height * img.scale * img.scale) * 4)
        return img
    }
    func clear() { mem.removeAllObjects(); cache.removeAllCachedResponses() }
}

/// صورة من سيرفرنا مع بديل أنيق لو ما وصلت
struct Img: View {
    let url: URL?; var mode: ContentMode = .fill
    @State private var ui: UIImage? = nil
    var body: some View {
        Group {
            if let i = ui { Image(uiImage: i).resizable().aspectRatio(contentMode: mode) }
            else { Rectangle().fill(DW.s2) }
        }
        .task(id: url) {
            guard let u = url else { ui = nil; return }
            if let c = ImgCache.shared.cached(u) { ui = c; return }
            ui = nil
            let i = await ImgCache.shared.load(u)
            if Task.isCancelled { return }
            withAnimation(.easeOut(duration: 0.2)) { ui = i }
        }
    }
}

/// بطاقة بوستر بنفس شكل الموقع: زوايا ١٦، زرّ «+» زجاجيّ لقائمتي، شارة الجودة، والاسم بالوسط
struct PosterCard: View {
    let item: Item; var progress: Double? = nil; var sub: String? = nil; var width: CGFloat? = 128
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing: 6) {
            Color.clear.aspectRatio(2/3, contentMode: .fit)
                .overlay(Img(url: Api.img(item.poster)))
                .overlay { if item.poster.isEmpty { Text(item.title).font(.cairo(12)).foregroundStyle(DW.tx3).multilineTextAlignment(.center).padding(8) } }
                .overlay(LinearGradient(colors: [Color.clear, Color.black.opacity(0.45)], startPoint: .center, endPoint: .bottom))
                .overlay(alignment: .topLeading) {
                    let on = store.isFav(item)
                    Image(systemName: on ? "checkmark" : "plus").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(on ? DW.onAm : .white).frame(width: 32, height: 32)
                        .background(on ? AnyShapeStyle(DW.am) : AnyShapeStyle(.ultraThinMaterial), in: Circle())
                        .overlay(Circle().stroke(Color(white: 1, opacity: 0.18)))
                        .padding(7).contentShape(Circle())
                        .highPriorityGesture(TapGesture().onEnded { withAnimation(.spring(response: 0.3)) { _ = store.toggle(item) } })
                }
                .overlay(alignment: .bottomLeading) {
                    if progress == nil, !item.ext.isEmpty {
                        Text(item.ext.uppercased()).font(.system(size: 9.5, weight: .heavy)).foregroundStyle(DW.green)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 5)).padding(7)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if item.isSeries {
                        Text("مسلسل").font(.cairo(10, .bold)).foregroundStyle(DW.am).padding(.horizontal, 6).padding(.vertical, 1)
                            .background(DW.bg.opacity(0.8), in: RoundedRectangle(cornerRadius: 6)).padding(8)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let p = progress {
                        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Color(white: 1, opacity: 0.25)); Capsule().fill(DW.am).frame(width: g.size.width * max(0.03, min(1, p))) } }
                            .frame(height: 4).padding(8).environment(\.layoutDirection, .leftToRight)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(white: 1, opacity: 0.08)))
                .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
            Text(item.title).font(.cairo(12.5, .semibold)).foregroundStyle(DW.tx).lineLimit(1).frame(maxWidth: .infinity)
            if let s = sub { Text(s).font(.cairo(11)).foregroundStyle(DW.tx3).lineLimit(1).frame(maxWidth: .infinity) }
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
            Text(cat.label).font(.cairo(15, .heavy)).foregroundStyle(DW.tx).lineLimit(1).padding(12)
        }
        .frame(width: 200, height: 112).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct SectionHeader: View {
    let title: String; var count: Int? = nil; var action: String? = nil; var onAction: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.cairo(19, .heavy)).foregroundStyle(DW.tx).lineLimit(1)
            if let c = count, c > 0 { CountPill(n: c) }
            Spacer()
            if let a = action, let f = onAction { Button(action: f) { AllPill(title: a) }.buttonStyle(.plain) }
        }
        .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 10)
    }
}

struct CountPill: View {
    let n: Int
    var body: some View {
        Text("\(n)").font(.system(size: 11.5, weight: .bold)).foregroundStyle(DW.tx2)
            .padding(.horizontal, 9).padding(.vertical, 3).background(.white.opacity(0.07), in: Capsule()).overlay(Capsule().stroke(Color(white: 1, opacity: 0.1)))
    }
}

struct AllPill: View {
    var title = "عرض الكلّ"
    var body: some View {
        HStack(spacing: 4) { Text(title).font(.cairo(12.5, .bold)); Image(systemName: "chevron.left").font(.system(size: 10, weight: .bold)) }
            .foregroundStyle(DW.tx2).padding(.horizontal, 12).padding(.vertical, 6).overlay(Capsule().stroke(Color(white: 1, opacity: 0.16)))
    }
}

struct ItemRowView: View {
    let title: String; let items: [Item]; var allDest: Dest? = nil; var count: Int? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(title).font(.cairo(19, .heavy)).foregroundStyle(DW.tx).lineLimit(1)
                CountPill(n: count ?? items.count)
                Spacer()
                if let d = allDest { NavigationLink(value: d) { AllPill() }.buttonStyle(.plain) }
            }.padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 10)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(items) { it in NavigationLink(value: Dest.item(it)) { PosterCard(item: it) }.buttonStyle(.plain) }
                }.padding(.horizontal, 16).padding(.bottom, 8)
            }
        }
    }
}

/// خلفيّة الموقع: داكن مع توهّج كحليّ خفيف من فوق
struct DWBackground: View {
    var body: some View {
        ZStack {
            DW.bg
            RadialGradient(colors: [DW.am.opacity(0.10), .clear], center: .top, startRadius: 0, endRadius: 520)
            RadialGradient(colors: [DW.am.opacity(0.05), .clear], center: .bottomLeading, startRadius: 0, endRadius: 420)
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
    /// نسخة محفوظة تنعرض فورًا لحدّ ما يوصل الجديد
    var stale: (() -> T?)? = nil
    /// سحب للتحديث: يجيب من السيرفر مباشرة
    var reload: (() async throws -> T)? = nil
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
                    if !DL.shared.done.isEmpty {
                        NavigationLink(value: Dest.downloads) {
                            Label("تنزيلاتي — شوفها بلا نت", systemImage: "arrow.down.circle.fill").font(.cairo(14, .bold)).foregroundStyle(DW.tx)
                                .padding(.horizontal, 18).frame(height: 44).overlay(Capsule().stroke(Color(white: 1, opacity: 0.25)))
                        }.buttonStyle(.plain).padding(.top, 6)
                    }
                }.frame(maxWidth: .infinity).padding(.top, 80)
            } else { ProgressView().tint(DW.am).frame(maxWidth: .infinity).padding(.top, 80) }
        }
        .task {
            if value == nil {
                if let s = stale?() { value = s }
                await run()
            }
        }
        .refreshable { if let r = reload, let v = try? await r() { value = v } }
    }
    private func run() async {
        failed = false
        do { value = try await load() } catch { if value == nil { failed = true } }
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces); if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
