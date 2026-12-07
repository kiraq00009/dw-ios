import SwiftUI
import PhotosUI
import AudioToolbox

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - 👥 الأصدقاء المرحلة ٣ (1.14) — نفس الموقع (friends-dw.js)
// صور وأغلفة · منتقي صور جاهزة · بحث بالاسم · الملفّ الشخصيّ · بلاغ/كتم · تنبيهات فوريّة (wait) · أرسل فلم · ＋ قائمتي
// ═══════════════════════════════════════════════════════════════════════════

/// سؤال تأكيد (نافذة وحدة لكلّ الصفحة)
struct FrAsk {
    let title: String
    let btn: String
    let run: () -> Void
}
/// نوع الصورة اللي نغيّرها: av = الصورة · cv = الغلاف
struct FrPicKind: Identifiable {
    let id: String
}
struct FrRecent: Hashable {
    var card: FrCard
    var ev: String
    var at: Double
}
struct FrProfileData {
    var who: FrUser
    var st: String          // me · friends · sent · in · none
    var cv: String
    var friends: Int
    var mutual: Int
    var since: Double
    var recent: [FrRecent]? // بس للأصدقاء ولي
}
struct FrSearchRow: Identifiable, Hashable {
    var who: FrUser
    var st: String          // friends · sent · in · none · code (من الكود)
    var mutual: Int
    var code: String = ""
    var id: String { who.u }
}
struct FrPreset: Identifiable, Hashable {
    var id: String
    var p: String
    var name: String
}

extension Fr {
    /// /api/fr/img/<24hex>.jpg|png|webp على نفس السيرفر
    static func picURL(_ p: String) -> URL? {
        if p.range(of: "^/api/fr/img/[a-f0-9]{24}\\.(jpg|png|webp)$", options: .regularExpression) == nil { return nil }
        return URL(string: Cfg.base + p)
    }
    /// تاريخ عربيّ مثل الموقع (ar-IQ، شهر بالاسم)
    static func dateAr(_ ms: Double) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar_IQ")
        f.dateStyle = .long
        f.timeStyle = .none
        return f.string(from: Date(timeIntervalSince1970: ms / 1000))
    }
    static func mutedText(_ until: Double) -> String {
        "ما تكدر ترسل طلبات لحدّ " + dateAr(until) + "، لأنّ ٣ أشخاص بلّغوا على طلباتك."
    }
    /// كود صديق (٦ حروف وأرقام، يقبل الشارحة بالنصّ) — نفس codeOf بالموقع
    static func codeOf(_ v: String) -> String? {
        let t = v.trimmingCharacters(in: .whitespaces)
        if t.range(of: "^[A-Za-z0-9]{3}-?[A-Za-z0-9]{3}$", options: .regularExpression) == nil { return nil }
        let c = String(t.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
        if c.count != 6 || !c.contains(where: { $0.isNumber }) || !c.contains(where: { $0.isLetter }) { return nil }
        return c
    }
    static func parseProfile(_ j: J) -> FrProfileData {
        var rec: [FrRecent]? = nil
        if let a = j["recent"] as? [J] {
            rec = a.compactMap { (o: J) -> FrRecent? in
                guard let c = card(o) else { return nil }
                return FrRecent(card: c, ev: Api.str(o, "ev"), at: num(o, "at"))
            }
        }
        return FrProfileData(who: user(j["who"]), st: Api.str(j, "st"), cv: Api.str(j, "cv"), friends: int(j, "friends"),
                             mutual: int(j, "mutual"), since: num(j, "since"), recent: rec)
    }
}

/// صوت الإشعارات (محفوظ بالجهاز، افتراضيًّا شغّال) — صوت نظام قصير، بلا لمس جلسة الصوت مال المشغّل
enum FrSnd {
    static var on: Bool {
        get { (UserDefaults.standard.object(forKey: "dw_fr_snd") as? Bool) ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "dw_fr_snd") }
    }
    static func ding(_ req: Bool) {
        if !on { return }
        AudioServicesPlaySystemSound(req ? 1057 : 1003)
    }
}

/// قصّ وسطيّ + تصغير + JPEG (الصورة ٣٢٠×٣٢٠ ≤ ٢٢٠ك، الغلاف ١٢٠٠×٤٠٠ ≤ ٦٠٠ك) ⇒ data URL
enum FrPic {
    static func encode(_ data: Data, cover: Bool) -> String? {
        guard let im = UIImage(data: data) else { return nil }
        let W: CGFloat = cover ? 1200 : 320
        let H: CGFloat = cover ? 400 : 320
        let iw = im.size.width, ih = im.size.height
        if iw <= 0 || ih <= 0 { return nil }
        let sc = max(W / iw, H / ih)
        let dw = iw * sc, dh = ih * sc
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: fmt)
        let out = renderer.image { (ctx: UIGraphicsImageRendererContext) in
            UIColor(red: 0x1C / 255.0, green: 0x18 / 255.0, blue: 0x19 / 255.0, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
            im.draw(in: CGRect(x: (W - dw) / 2, y: (H - dh) / 2, width: dw, height: dh))
        }
        let lim = cover ? 600_000 : 220_000
        var q: CGFloat = 0.86
        guard var jpg = out.jpegData(compressionQuality: q) else { return nil }
        while jpg.count > lim && q > 0.4 {
            q -= 0.12
            guard let d = out.jpegData(compressionQuality: q) else { break }
            jpg = d
        }
        return "data:image/jpeg;base64," + jpg.base64EncodedString()
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - الحلقة الفوريّة (long-poll /api/fr/wait) + الإشعار فوك الشاشة
// ═══════════════════════════════════════════════════════════════════════════
struct FrBanner: Identifiable, Equatable {
    let id = UUID()
    var req: Bool
    var who: FrUser
    var text: String
}

@MainActor
final class FrPulse: ObservableObject {
    static let shared = FrPulse()
    @Published var banner: FrBanner? = nil
    @Published var toast: String? = nil
    /// يزيد كلّ ما توصل رسالة (المحادثة والصندوق يتحدّثون)
    @Published private(set) var msgTick = 0
    /// يزيد كلّ ما يوصل/ينجاوب طلب (صفحة أصدقائي تتحدّث)
    @Published private(set) var reqTick = 0
    private(set) var lastFrom = ""
    /// المحادثة المفتوحة هسّه — رسالة منه ⇒ نحدّثها بلا إشعار
    var openThread = ""
    private var mid = -1
    private var rat = 0
    private var err = 0
    private var tok = ""
    /// جلسة خاصّة: السيرفر يمسك الطلب لحدّ ٢٥ث، فمهلتنا ٤٠ث (جلسة Api مهلتها ٢٥ث)
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 40
        c.timeoutIntervalForResource = 45
        c.httpAdditionalHeaders = ["User-Agent": "Dawwirli-iOS/1.14"]
        return URLSession(configuration: c)
    }()

    /// تمشي لحدّ ما تنلغي المهمّة (التطبيق راح للخلفيّة، أو تغيّر الحساب) — RootView يشغّلها
    func run(token: String) async {
        if token != tok { tok = token; mid = -1; rat = 0 }
        err = 0
        while !Task.isCancelled {
            let t0 = Date()
            let (s, j) = await call(token)
            if Task.isCancelled { return }
            var delay: Double = 0.25
            if s == 200 {
                err = 0
                let first = mid < 0
                var nw = false
                let nm = Fr.int(j, "mid"), nr = Fr.int(j, "rat")
                if !first, nm > mid, let l = j["last"] as? J, Fr.int(l, "id") > mid {
                    nw = true
                    onMsg(l)
                }
                if !first, nr > rat, let q = j["req"] as? J {
                    nw = true
                    onReq(q)
                }
                mid = max(0, nm)
                rat = nr
                FrHub.shared.setCounts(unread: Fr.int(j, "unread"), inN: Fr.int(j, "inN"))
                // رجع بسرعة بلا شي جديد (جهاز ثاني فاتح) ⇒ نتمهّل حتى ما نضغط السيرفر
                if !first && !nw && Date().timeIntervalSince(t0) < 1.5 { delay = 12 }
            } else {
                err += 1
                delay = s == 401 ? 30 : min(60, 1.5 * pow(2.0, Double(min(err, 10))))
            }
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        }
    }

    private func call(_ token: String) async -> (Int, J) {
        let b: J = ["token": token, "mid": mid, "rat": rat]
        guard let u = URL(string: Cfg.base + "/api/fr/wait"), let data = try? JSONSerialization.data(withJSONObject: b) else { return (0, [:]) }
        var r = URLRequest(url: u, timeoutInterval: 40)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = data
        guard let res = try? await session.data(for: r), let h = res.1 as? HTTPURLResponse else { return (0, [:]) }
        let j = ((try? JSONSerialization.jsonObject(with: res.0)) as? J) ?? [:]
        return (h.statusCode, j)
    }

    /// last = {id, who, body, card: "اسم العمل" أو "", inv, at}
    private func onMsg(_ l: J) {
        let who = Fr.user(l["who"])
        FrHub.shared.invalidate()
        lastFrom = who.u
        msgTick += 1
        if !openThread.isEmpty && openThread == who.u { return }
        let body = Api.str(l, "body")
        let card = Api.str(l, "card")
        var pv = "رسالة جديدة"
        if Fr.flag(l, "inv") { pv = "🎬 دعاك تتفرّجون سوا" }
        else if !card.isEmpty && body.isEmpty { pv = "🎬 أرسلّك «" + Api.clean(card) + "»" }
        else if !body.isEmpty { pv = body }
        let b = FrBanner(req: false, who: who, text: pv)
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { banner = b }
        FrSnd.ding(false)
    }
    /// req = {u, n, av?, at, mutual}
    private func onReq(_ q: J) {
        let who = Fr.user(q)
        let m = Fr.int(q, "mutual")
        FrHub.shared.invalidate()
        reqTick += 1
        let t = "يريد يصير صديقك" + (m > 0 ? " · " + Fr.ar(m) + " مشتركين" : "")
        let b = FrBanner(req: true, who: who, text: t)
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { banner = b }
        FrSnd.ding(true)
    }
    /// أزرار إشعار الطلب: ok · no · rep
    func answer(_ b: FrBanner, _ a: String) {
        withAnimation { banner = nil }
        var body: J = ["user": b.who.u, "ok": a == "ok" ? 1 : 0]
        if a == "rep" { body["rep"] = 1 }
        Task {
            let (s, _) = await Fr.call("answer", body)
            if s != 200 { self.say("ما صار، جرّب من «أصدقائي»"); return }
            let t: String = a == "ok" ? "صرتوا أصدقاء ويّا " + b.who.shown + " 🎉" : (a == "rep" ? "وصل البلاغ وانرفض الطلب" : "انرفض الطلب")
            self.say(t)
            FrHub.shared.invalidate()
            self.reqTick += 1
            await FrHub.shared.loadFeed(force: true)
        }
    }
    func say(_ t: String) { withAnimation { toast = t } }
}

/// الإشعار المنبثق (زجاج فوك الصفحة) + إشعار صغير تحت — بـRootView
struct FrBannerHost: View {
    @ObservedObject private var pulse = FrPulse.shared
    let open: (Dest) -> Void
    @State private var askRep: FrBanner? = nil

    var body: some View {
        VStack(spacing: 0) {
            if let b = pulse.banner {
                card(b)
                    .id(b.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: b.id) { await autoHide(b) }
            }
            Spacer(minLength: 0)
            if let t = pulse.toast {
                Text(t).font(.cairo(14, .bold)).foregroundStyle(DW.tx).multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(DW.s2, in: Capsule())
                    .overlay(Capsule().stroke(Color(white: 1, opacity: 0.12)))
                    .padding(.horizontal, 20).padding(.bottom, 92)
                    .transition(.opacity)
                    .task(id: t) { await hideToast(t) }
            }
        }
        .confirmationDialog(repTitle, isPresented: Binding(get: { askRep != nil }, set: { if !$0 { askRep = nil } }), titleVisibility: .visible, presenting: askRep) { b in
            Button("بلّغ", role: .destructive) { pulse.answer(b, "rep") }
        }
    }

    private var repTitle: String {
        let n = askRep?.who.shown ?? ""
        return "تبلّغ عن " + n + "؟ ينرفض طلبه، واللي يوصله ٣ بلاغات ينكتم أسبوع."
    }

    private func card(_ b: FrBanner) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button { go(b) } label: {
                    HStack(spacing: 12) {
                        FrAvatar(user: b.who, size: 42)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(b.who.shown).font(.cairo(15, .bold)).foregroundStyle(DW.tx).lineLimit(1)
                            Text(b.text).font(.cairo(13)).foregroundStyle(DW.tx2).lineLimit(2)
                        }
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                if !b.req {
                    FrBtn(title: "ردّ", primary: true) { go(b) }
                }
                Button { close() } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(DW.tx2)
                        .frame(width: 30, height: 30).background(DW.s2, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel("سدّ الإشعار")
            }
            if b.req {
                HStack(spacing: 6) {
                    FrBtn(title: "اقبل", primary: true) { pulse.answer(b, "ok") }
                    FrBtn(title: "ارفض") { pulse.answer(b, "no") }
                    FrBtn(title: "بلّغ", red: true) { askRep = b }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .background(DW.s1.opacity(0.85), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(white: 1, opacity: 0.12)))
        .shadow(color: Color.black.opacity(0.45), radius: 16, y: 6)
        .padding(.horizontal, 12).padding(.top, 6)
        .gesture(DragGesture(minimumDistance: 14).onEnded { (v: DragGesture.Value) in
            if v.translation.height < -20 { close() }
        })
    }

    private func close() { withAnimation { pulse.banner = nil } }
    private func go(_ b: FrBanner) {
        close()
        open(b.req ? Dest.frProfile(user: b.who.u) : Dest.frThread(user: b.who.u, name: b.who.shown))
    }
    private func autoHide(_ b: FrBanner) async {
        try? await Task.sleep(nanoseconds: b.req ? 15_000_000_000 : 8_000_000_000)
        if Task.isCancelled { return }
        if pulse.banner?.id == b.id && askRep == nil { close() }
    }
    private func hideToast(_ t: String) async {
        try? await Task.sleep(nanoseconds: 2_600_000_000)
        if Task.isCancelled { return }
        if pulse.toast == t { withAnimation { pulse.toast = nil } }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - بطاقة «ملفّي» أوّل صفحة أصدقائي
// ═══════════════════════════════════════════════════════════════════════════
/// شكل FrBtn بس كرابط
struct FrBtnLabel: View {
    let title: String
    var primary = false
    var body: some View {
        Text(title).font(.cairo(13, .bold)).lineLimit(1)
            .foregroundStyle(primary ? DW.onAm : DW.tx)
            .padding(.horizontal, 13).frame(height: 36)
            .background(primary ? AnyShapeStyle(DW.am) : AnyShapeStyle(DW.s2), in: Capsule())
    }
}

/// الغلاف (صورة أو تدرّج)
struct FrCover: View {
    let cv: String
    var height: CGFloat = 116
    var body: some View {
        Color.clear.frame(height: height).frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [DW.amDeep.opacity(0.6), DW.s2], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                if let u = Fr.picURL(cv) { Img(url: u) }
            }
            .clipped()
    }
}

/// صورة كبيرة + شارة الكاميرا (لصاحب الملفّ)
struct FrBigAvatar: View {
    let user: FrUser
    var size: CGFloat = 84
    var camera = false
    var body: some View {
        FrAvatar(user: user, size: size)
            .overlay(Circle().stroke(DW.s1, lineWidth: 4))
            .overlay(alignment: .bottomTrailing) {
                if camera {
                    Text("📷").font(.system(size: 13)).frame(width: 28, height: 28)
                        .background(DW.s2, in: Circle()).overlay(Circle().stroke(DW.s1, lineWidth: 2))
                }
            }
    }
}

struct FrMyCard: View {
    let s: FrState
    let onPic: (String) -> Void
    let onDel: (String) -> Void
    @State private var snd = FrSnd.on

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            cover
            head.padding(.horizontal, 16).padding(.top, -46)
            buttons.padding(.horizontal, 16)
            Rectangle().fill(DW.line).frame(height: 1).padding(.horizontal, 16)
            Toggle(isOn: Binding(get: { snd }, set: { v in setSnd(v) })) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("صوت الإشعارات").font(.cairo(14.5, .bold)).foregroundStyle(DW.tx)
                    Text("نغمة لمّا توصلك رسالة أو طلب صداقة").font(.cairo(12)).foregroundStyle(DW.tx3)
                }
            }
            .tint(DW.am)
            .padding(.horizontal, 16).padding(.bottom, 14)
        }
        .background(DW.s1)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(white: 1, opacity: 0.07)))
    }

    private var cover: some View {
        FrCover(cv: s.cv)
            .overlay(alignment: .topLeading) {
                Button { onPic("cv") } label: {
                    Text(s.cv.isEmpty ? "＋ غلاف" : "غيّر الغلاف").font(.cairo(12, .bold)).foregroundStyle(Color.white)
                        .padding(.horizontal, 11).frame(height: 30).background(Color.black.opacity(0.55), in: Capsule())
                }.buttonStyle(.plain).padding(10)
            }
    }

    private var head: some View {
        HStack(alignment: .bottom, spacing: 12) {
            Button { onPic("av") } label: { FrBigAvatar(user: s.me, size: 84, camera: true) }
                .buttonStyle(.plain).accessibilityLabel("غيّر صورتك")
            VStack(alignment: .leading, spacing: 1) {
                Text(s.me.shown).font(.cairo(18, .heavy)).foregroundStyle(DW.tx).lineLimit(1)
                Text("@" + s.me.u + " · " + Fr.ar(s.friends.count) + " صديق").font(.cairo(12.5)).foregroundStyle(DW.tx3).lineLimit(1)
            }
            .padding(.bottom, 6)
            Spacer(minLength: 0)
        }
    }

    private var buttons: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                FrBtn(title: "غيّر الصورة", primary: true) { onPic("av") }
                FrBtn(title: "غيّر الغلاف") { onPic("cv") }
                NavigationLink(value: Dest.frProfile(user: s.me.u)) { FrBtnLabel(title: "شوف ملفّي") }.buttonStyle(.plain)
            }
            if !s.me.av.isEmpty || !s.cv.isEmpty {
                HStack(spacing: 6) {
                    if !s.me.av.isEmpty { FrBtn(title: "شيل الصورة", red: true) { onDel("av") } }
                    if !s.cv.isEmpty { FrBtn(title: "شيل الغلاف", red: true) { onDel("cv") } }
                }
            }
        }
    }

    private func setSnd(_ v: Bool) {
        snd = v
        FrSnd.on = v
        if v { FrSnd.ding(false) }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - منتقي الصورة/الغلاف: من جهازك، أو جاهزة (ممثلين · لقطات أفلام ومسلسلات)
// ═══════════════════════════════════════════════════════════════════════════
struct FrPicSheet: View {
    let kind: String
    /// (نصّ الإشعار، تغيّرت؟)
    let done: (String, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var list: [FrPreset] = []
    @State private var base = "https://image.tmdb.org/t/p/"
    @State private var loaded = false
    @State private var failed = false
    @State private var q = ""
    @State private var busy = false
    @State private var sel = ""
    @State private var note = ""
    @State private var picked: PhotosPickerItem? = nil

    private var cv: Bool { kind == "cv" }
    private var shown: [FrPreset] {
        let s = q.trimmingCharacters(in: .whitespaces).lowercased()
        if s.isEmpty { return list }
        return list.filter { $0.name.lowercased().contains(s) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(cv ? "اختار غلاف" : "اختار صورتك").font(.cairo(18, .heavy)).foregroundStyle(DW.tx)
                    FrHint(text: cv ? "لقطة من فلم أو مسلسل تحبّه، أو صورة من جهازك." : "ممثّلك المفضّل، أو صورة من جهازك.")
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $picked, matching: .images) {
                            HStack(spacing: 6) {
                                if busy && sel.isEmpty { ProgressView().tint(DW.onAm) }
                                Text("📷 من جهازك").font(.cairo(14, .bold))
                            }
                            .foregroundStyle(DW.onAm).padding(.horizontal, 16).frame(height: 40)
                            .background(DW.am, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                        if !note.isEmpty { Text(note).font(.cairo(12.5)).foregroundStyle(DW.tx2).lineLimit(2) }
                    }
                    TextField("", text: Binding(get: { q }, set: { q = String($0.prefix(40)) }), prompt: Text(cv ? "دوّر باسم الفلم" : "دوّر باسم الممثل").foregroundColor(DW.tx3))
                        .font(.cairo(14.5)).foregroundStyle(DW.tx)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(.horizontal, 14).frame(height: 44)
                        .background(DW.s2, in: RoundedRectangle(cornerRadius: 12))
                    grid
                }
                .padding(16)
            }
            .background(DW.bg.ignoresSafeArea())
            .scrollDismissesKeyboard(.immediately)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } } }
        }
        .task { await loadPresets() }
        .onChange(of: picked) { it in
            if let it { upload(it) }
        }
    }

    @ViewBuilder private var grid: some View {
        if !loaded {
            ProgressView().tint(DW.am).frame(maxWidth: .infinity).padding(.top, 20)
        } else if failed {
            FrHint(text: "ما كدرنا نجيب الصور الجاهزة هسّه. تكدر ترفع من جهازك.")
        } else if shown.isEmpty {
            FrHint(text: "ما لكينا شي بهالاسم.")
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: cv ? 150 : 84), spacing: 10)], spacing: 12) {
                ForEach(shown) { x in
                    Button { choose(x) } label: { cell(x) }.buttonStyle(.plain).disabled(busy)
                }
            }
        }
    }

    private func cell(_ x: FrPreset) -> some View {
        let size = cv ? "w300" : "w185"
        let u = Api.img(base + size + x.p, size)
        let dim = busy && sel != x.id
        return VStack(spacing: 5) {
            if cv {
                Color.clear.aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .overlay(Img(url: u))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                Color.clear.aspectRatio(1, contentMode: .fit)
                    .overlay(Img(url: u))
                    .clipShape(Circle())
            }
            Text(x.name).font(.cairo(11.5)).foregroundStyle(DW.tx2).lineLimit(1)
        }
        .overlay {
            if busy && sel == x.id { ProgressView().tint(DW.am) }
        }
        .opacity(dim ? 0.45 : 1)
        .contentShape(Rectangle())
    }

    private func loadPresets() async {
        guard let d = try? await Api.obj("/api/fr/presets") else { failed = true; loaded = true; return }
        let b = Api.str(d, "img")
        if !b.isEmpty { base = b }
        let arr = (d[cv ? "covers" : "actors"] as? [J]) ?? []
        list = arr.compactMap { (o: J) -> FrPreset? in
            let id = Api.str(o, "id"), p = Api.str(o, "p")
            if id.isEmpty || p.isEmpty { return nil }
            return FrPreset(id: id, p: p, name: Api.str(o, cv ? "t" : "n"))
        }
        loaded = true
    }

    private func choose(_ x: FrPreset) {
        if busy { return }
        busy = true
        sel = x.id
        Task {
            let (s, j) = await Fr.call("pic", ["kind": kind, "preset": x.id])
            busy = false
            finish(s, j)
        }
    }

    /// الصورة تنقرا وتنرفع والنافذة مفتوحة، وبعدين تنسدّ
    private func upload(_ it: PhotosPickerItem) {
        if busy { return }
        busy = true
        sel = ""
        note = "لحظة، نجهّز الصورة…"
        Task {
            let raw: Data? = try? await it.loadTransferable(type: Data.self)
            guard let d = raw, let enc = FrPic.encode(d, cover: cv) else {
                busy = false
                picked = nil
                note = "هالملفّ مو صورة نكدر نقراها. جرّب JPG أو PNG."
                return
            }
            let (s, j) = await Fr.call("pic", ["kind": kind, "data": enc])
            busy = false
            finish(s, j)
        }
    }

    private func finish(_ s: Int, _ j: J) {
        if s == 200 {
            done(cv ? "تغيّر الغلاف ✨" : "تغيّرت صورتك ✨", true)
        } else {
            done(Api.str(j, "error") == "slow_down" ? "غيّرت هواية. ارجع بعد ساعة." : "ما انحفظت. جرّب وحدة ثانية.", false)
        }
        dismiss()
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - «دوّر على صديق»: بحث حيّ بالاسم (٣٠٠ms) + الكود ⇒ peek ثمّ request {code}
// ═══════════════════════════════════════════════════════════════════════════
struct FrSearchBox: View {
    let refresh: () async -> Void
    let toast: (String) -> Void
    @State private var q = ""
    @State private var rows: [FrSearchRow] = []
    @State private var note = ""
    @State private var busy = false
    @State private var nonce = 0

    var body: some View {
        FrBox(title: "دوّر على صديق") {
            TextField("", text: Binding(get: { q }, set: { q = String($0.prefix(40)) }), prompt: Text("اكتب اسمه أو كوده").foregroundColor(DW.tx3))
                .font(.cairo(15)).foregroundStyle(DW.tx)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.search).onSubmit(submit)
                .padding(.horizontal, 14).frame(height: 46)
                .background(DW.bg, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DW.line))
                .padding(.top, 4)
            if busy && rows.isEmpty {
                ProgressView().tint(DW.am).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            ForEach(rows) { r in
                FrPersonRow(user: r.who, note: r.mutual > 0 ? Fr.ar(r.mutual) + " أصدقاء مشتركين" : "") { buttons(r) }
            }
            if !note.isEmpty { FrHint(text: note) }
        }
        .task(id: q) { await run(q, delay: true) }
    }

    @ViewBuilder private func buttons(_ r: FrSearchRow) -> some View {
        switch r.st {
        case "friends":
            NavigationLink(value: Dest.frThread(user: r.who.u, name: r.who.shown)) { FrBtnLabel(title: "راسله") }.buttonStyle(.plain)
        case "sent":
            HStack(spacing: 6) {
                Text("انرسل ✓").font(.cairo(12.5, .bold)).foregroundStyle(DW.green)
                FrBtn(title: "ألغِ") { act("cancel", r) }
            }
        case "in":
            FrBtn(title: "اقبل", primary: true) { act("answer", r) }
        case "me":
            EmptyView()
        default:
            FrBtn(title: "أرسل طلب", primary: true) { act(r.st == "code" ? "reqcode" : "request", r) }
        }
    }

    private func run(_ v0: String, delay: Bool) async {
        let v = v0.trimmingCharacters(in: .whitespaces)
        if v.count < 2 {
            rows = []
            busy = false
            if delay { note = "" }
            return
        }
        if delay {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if Task.isCancelled { return }
        }
        nonce += 1
        let n = nonce
        busy = true
        var out: [FrSearchRow]? = nil
        var errNote = "ما كدرنا ندوّر هسّه."
        if let c = Fr.codeOf(v) {
            let (s, j) = await Fr.call("peek", ["code": c])
            if Task.isCancelled { return }
            if s == 200 {
                let st = Fr.flag(j, "friend") ? "friends" : "code"
                out = [FrSearchRow(who: Fr.user(j["who"]), st: st, mutual: Fr.int(j, "mutual"), code: c)]
            }
        }
        if out == nil {
            let (s, j) = await Fr.call("search", ["q": v])
            if Task.isCancelled { return }
            if s == 200 {
                out = ((j["rows"] as? [J]) ?? []).map { (o: J) -> FrSearchRow in
                    FrSearchRow(who: Fr.user(o), st: Api.str(o, "st"), mutual: Fr.int(o, "mutual"))
                }
            } else if Api.str(j, "error") == "slow_down" {
                errNote = "بحثت هواية. استريح شوية وارجع."
            }
        }
        if n != nonce { return }
        busy = false
        if let o = out {
            rows = o
            note = o.isEmpty ? "ما لكينا أحد بهالاسم. جرّب اسم ثاني، أو اطلب كوده." : ""
        } else {
            rows = []
            note = errNote
        }
    }

    /// Enter: الكود يرسل طلب على طول (وإذا فشل نجرّبه كاسم)، والاسم يدوّر فورًا
    private func submit() {
        let v = q.trimmingCharacters(in: .whitespaces)
        if v.isEmpty { return }
        guard let c = Fr.codeOf(v) else {
            Task { await run(v, delay: false) }
            return
        }
        Task {
            var (s, j) = await Fr.call("request", ["code": c])
            if s != 200 { (s, j) = await Fr.call("request", ["user": v]) }
            if s != 200 { note = Fr.err(j); return }
            let n = Fr.user(j["who"]).shown
            note = Api.str(j, "state") == "friends" ? "صرتوا أصدقاء ويّا " + n + " 🎉" : "انرسل الطلب لـ" + n + ". أوّل ما يوافق يبيّن عندك."
            FrHub.shared.invalidate()
            await refresh()
        }
    }

    private func act(_ a: String, _ r: FrSearchRow) {
        let p = a == "reqcode" ? "request" : a
        var b: J = ["user": r.who.u]
        if a == "reqcode" { b = ["code": r.code] }
        if a == "answer" { b["ok"] = 1 }
        Task {
            let (s, j) = await Fr.call(p, b)
            if s != 200 { toast(Fr.err(j)); return }
            if p == "request" {
                toast(Api.str(j, "state") == "friends" ? "صرتوا أصدقاء 🎉" : "انرسل الطلب. أوّل ما يوافق يبيّن عندك.")
            } else if p == "answer" {
                toast("صرتوا أصدقاء 🎉")
            }
            FrHub.shared.invalidate()
            await refresh()
            await run(q, delay: false)
        }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - الملفّ الشخصيّ (#/u/اسم بالموقع)
// ═══════════════════════════════════════════════════════════════════════════
struct FrProfileView: View {
    let user: String
    @StateObject private var acc = Account.shared
    @State private var d: FrProfileData? = nil
    @State private var missing = false
    @State private var toast: String? = nil
    @State private var pic: FrPicKind? = nil
    @State private var ask: FrAsk? = nil
    private let cols = [GridItem(.adaptive(minimum: 104), spacing: 10)]

    var body: some View {
        ScrollView {
            if !acc.signedIn {
                FrGuest().padding(16)
            } else if let p = d {
                content(p)
            } else if missing {
                VStack(spacing: 12) {
                    Text("هالحساب مو موجود، أو ما تكدر تشوفه.").font(.cairo(15)).foregroundStyle(DW.tx2).multilineTextAlignment(.center)
                    NavigationLink(value: Dest.friends) { Text("أصدقائي").font(.cairo(14, .bold)).foregroundStyle(DW.am) }.buttonStyle(.plain)
                }
                .padding(.top, 60).padding(.horizontal, 16)
            } else {
                ProgressView().tint(DW.am).padding(.top, 80)
            }
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle(d?.who.shown ?? "الملفّ").navigationBarTitleDisplayMode(.inline)
        .frToast($toast)
        .task(id: acc.token) { await load() }
        .refreshable { await load() }
        .confirmationDialog(ask?.title ?? "", isPresented: Binding(get: { ask != nil }, set: { if !$0 { ask = nil } }), titleVisibility: .visible, presenting: ask) { a in
            Button(a.btn, role: .destructive) { a.run() }
        }
        .sheet(item: $pic) { k in
            FrPicSheet(kind: k.id) { t, ok in
                toast = t
                if ok { Task { await load() } }
            }
            .environment(\.layoutDirection, .rightToLeft)
        }
    }

    private func content(_ p: FrProfileData) -> some View {
        let me = p.st == "me"
        return VStack(alignment: .leading, spacing: 12) {
            FrCover(cv: p.cv, height: 150)
                .overlay(alignment: .topLeading) {
                    if me {
                        Button { pic = FrPicKind(id: "cv") } label: {
                            Text(p.cv.isEmpty ? "＋ غلاف" : "غيّر الغلاف").font(.cairo(12, .bold)).foregroundStyle(Color.white)
                                .padding(.horizontal, 11).frame(height: 30).background(Color.black.opacity(0.55), in: Capsule())
                        }.buttonStyle(.plain).padding(10)
                    }
                }
            header(p, me: me).padding(.horizontal, 16).padding(.top, -56)
            Text(meta(p)).font(.cairo(13)).foregroundStyle(DW.tx2).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
            actions(p).padding(.horizontal, 16)
            recent(p, me: me).padding(.horizontal, 16).padding(.top, 6)
        }
        .padding(.bottom, 24)
    }

    private func header(_ p: FrProfileData, me: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            if me {
                Button { pic = FrPicKind(id: "av") } label: { FrBigAvatar(user: p.who, size: 96, camera: true) }
                    .buttonStyle(.plain).accessibilityLabel("غيّر صورتك")
            } else {
                FrBigAvatar(user: p.who, size: 96)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(p.who.shown).font(.cairo(22, .heavy)).foregroundStyle(DW.tx).lineLimit(1)
                Text("@" + p.who.u).font(.cairo(13)).foregroundStyle(DW.tx3).lineLimit(1)
                    .environment(\.layoutDirection, .leftToRight)
            }
            .padding(.bottom, 8)
            Spacer(minLength: 0)
        }
    }

    /// «N أصدقاء · صديق مشترك واحد / N أصدقاء مشتركين · ويّا دورلي من <date>»
    private func meta(_ p: FrProfileData) -> String {
        var m: [String] = [Fr.ar(p.friends) + (p.friends == 1 ? " صديق" : " أصدقاء")]
        if p.mutual > 0 { m.append(p.mutual == 1 ? "صديق مشترك واحد" : Fr.ar(p.mutual) + " أصدقاء مشتركين") }
        if p.since > 0 { m.append("ويّا دورلي من " + Fr.dateAr(p.since)) }
        return m.joined(separator: " · ")
    }

    @ViewBuilder private func actions(_ p: FrProfileData) -> some View {
        switch p.st {
        case "me":
            HStack(spacing: 6) {
                FrBtn(title: "غيّر صورتك", primary: true) { pic = FrPicKind(id: "av") }
                FrBtn(title: "غيّر الغلاف") { pic = FrPicKind(id: "cv") }
            }
        case "friends":
            HStack(spacing: 6) {
                NavigationLink(value: Dest.frThread(user: p.who.u, name: p.who.shown)) { FrBtnLabel(title: "راسله", primary: true) }.buttonStyle(.plain)
                FrBtn(title: "ألغِ الصداقة") { askRemove(p.who) }
                FrBtn(title: "احظر", red: true) { askBlock(p.who) }
            }
        case "in":
            HStack(spacing: 6) {
                FrBtn(title: "اقبل الطلب", primary: true) { run("answer", p.who, ok: 1) }
                FrBtn(title: "ارفض") { run("answer", p.who, ok: 0) }
                FrBtn(title: "بلّغ", red: true) { askReport(p.who) }
            }
        case "sent":
            HStack(spacing: 8) {
                Text("انرسل الطلب ✓").font(.cairo(13, .bold)).foregroundStyle(DW.green)
                FrBtn(title: "ألغِ الطلب") { run("cancel", p.who) }
            }
        default:
            HStack(spacing: 6) {
                FrBtn(title: "أرسل طلب صداقة", primary: true) { run("request", p.who) }
                FrBtn(title: "احظر", red: true) { askBlock(p.who) }
            }
        }
    }

    @ViewBuilder private func recent(_ p: FrProfileData, me: Bool) -> some View {
        if let r = p.recent {
            VStack(alignment: .leading, spacing: 10) {
                Text(me ? "اللي شفته مؤخّرًا" : "اللي شافه مؤخّرًا").font(.cairo(19, .heavy)).foregroundStyle(DW.tx)
                if r.isEmpty {
                    FrHint(text: me ? "بعدك ما شفت شي هالشهر." : "ما يبيّن نشاطه، أو بعده ما شاف شي.")
                } else {
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(Array(r.enumerated()), id: \.offset) { _, x in
                            NavigationLink(value: Dest.item(x.card.item)) {
                                PosterCard(item: x.card.item, sub: x.ev == "d" ? "خلّصه" : "يتفرّج", width: nil)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        } else {
            Text("🔒 صيروا أصدقاء حتى تشوفون شنو يتفرّج واحدكم الثاني.")
                .font(.cairo(14)).foregroundStyle(DW.tx2).fixedSize(horizontal: false, vertical: true)
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(DW.s1, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(white: 1, opacity: 0.07)))
        }
    }

    private func askRemove(_ u: FrUser) {
        ask = FrAsk(title: "تلغي الصداقة؟ ما يوصله إشعار.", btn: "ألغِ الصداقة") { run("remove", u) }
    }
    private func askBlock(_ u: FrUser) {
        ask = FrAsk(title: "تحظره؟ تنمسح الصداقة وما يكدر يرسلّك طلب ولا يشوف نشاطك.", btn: "احظر") { run("block", u) }
    }
    private func askReport(_ u: FrUser) {
        ask = FrAsk(title: "تبلّغ عن هالطلب؟ ينرفض، واللي يوصله ٣ بلاغات ينكتم أسبوع عن إرسال الطلبات.", btn: "بلّغ") { run("answer", u, ok: 0, rep: true) }
    }

    private func load() async {
        guard acc.signedIn else { return }
        let (s, j) = await Fr.call("profile", ["user": user])
        if s == 200 {
            d = Fr.parseProfile(j)
            missing = false
        } else if s == 400 || s == 401 || d == nil {
            d = nil
            missing = true
        }
    }

    /// request · cancel · answer · remove · block
    private func run(_ a: String, _ u: FrUser, ok: Int? = nil, rep: Bool = false) {
        var b: J = ["user": u.u]
        if let ok { b["ok"] = ok }
        if rep { b["rep"] = 1 }
        Task {
            let (s, j) = await Fr.call(a, b)
            if s != 200 { toast = Fr.err(j); return }
            if a == "answer" {
                toast = ok == 1 ? "صرتوا أصدقاء 🎉" : (rep ? "وصل البلاغ وانرفض الطلب" : "انرفض الطلب")
            } else if a == "request" {
                toast = Api.str(j, "state") == "friends" ? "صرتوا أصدقاء 🎉" : "انرسل الطلب. أوّل ما يوافق يبيّن عندك."
            }
            FrHub.shared.invalidate()
            await load()
        }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - 🎬 أرسل فلم من داخل المحادثة: بحث بمكتبة دورلي + «قائمتي» كاقتراحات
// ═══════════════════════════════════════════════════════════════════════════
struct FrFilmPicker: View {
    let to: String
    let name: String
    /// (نصّ الإشعار، انرسل؟)
    let done: (String, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = Store.shared
    @State private var q = ""
    @State private var res: [Item] = []
    @State private var loading = false
    @State private var failed = false
    @State private var busy = false
    private let cols = [GridItem(.adaptive(minimum: 100), spacing: 10)]
    private var mine: [Item] { Array(store.fav.prefix(12)) }
    private var typed: Bool { q.trimmingCharacters(in: .whitespaces).count >= 2 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("أرسل فلم لـ" + name).font(.cairo(18, .heavy)).foregroundStyle(DW.tx).lineLimit(1)
                    TextField("", text: Binding(get: { q }, set: { q = String($0.prefix(60)) }), prompt: Text("اسم الفلم أو المسلسل").foregroundColor(DW.tx3))
                        .font(.cairo(14.5)).foregroundStyle(DW.tx)
                        .autocorrectionDisabled().submitLabel(.search)
                        .padding(.horizontal, 14).frame(height: 44)
                        .background(DW.s2, in: RoundedRectangle(cornerRadius: 12))
                    results
                }
                .padding(16)
            }
            .background(DW.bg.ignoresSafeArea())
            .scrollDismissesKeyboard(.immediately)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } } }
        }
        .task(id: q) { await search() }
    }

    @ViewBuilder private var results: some View {
        if !typed {
            if mine.isEmpty {
                FrHint(text: "اكتب اسم الفلم حتى يطلع.")
            } else {
                FrHint(text: "من قائمتي")
                grid(mine)
            }
        } else if loading && res.isEmpty {
            ProgressView().tint(DW.am).frame(maxWidth: .infinity).padding(.top, 20)
        } else if failed {
            FrHint(text: "ما كدرنا ندوّر هسّه.")
        } else if res.isEmpty {
            FrHint(text: "ما لكينا شي بهالاسم.")
        } else {
            grid(res)
        }
    }

    private func grid(_ items: [Item]) -> some View {
        LazyVGrid(columns: cols, spacing: 12) {
            ForEach(items) { it in
                Button { send(it) } label: { FrFilmCell(it: it) }.buttonStyle(.plain).disabled(busy)
            }
        }
    }

    private func search() async {
        let v = q.trimmingCharacters(in: .whitespaces)
        if v.count < 2 {
            res = []
            loading = false
            failed = false
            return
        }
        try? await Task.sleep(nanoseconds: 280_000_000)
        if Task.isCancelled { return }
        loading = true
        let r: [Item]? = try? await Api.search(v)
        if Task.isCancelled { return }
        loading = false
        if let r {
            res = Array(r.prefix(24))
            failed = false
        } else {
            res = []
            failed = true
        }
    }

    private func send(_ it: Item) {
        if busy { return }
        busy = true
        let c = FrCard(kind: it.isSeries ? "series" : "movie", tid: it.id, name: it.name, poster: it.poster)
        Task {
            let (s, j) = await Fr.call("send", ["user": to, "card": c.json])
            busy = false
            if s == 200 {
                done("انرسل «" + c.title + "» 🎬", true)
            } else {
                done(Api.str(j, "error") == "slow_down" ? "بطّئ شوية" : "ما انرسل", false)
            }
            dismiss()
        }
    }
}

struct FrFilmCell: View {
    let it: Item
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear.aspectRatio(2.0 / 3.0, contentMode: .fit)
                .overlay(Img(url: Api.img(it.poster, "w185")))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Text(it.title).font(.cairo(12, .bold)).foregroundStyle(DW.tx).lineLimit(1)
            if !it.year.isEmpty {
                Text(it.year).font(.cairo(11)).foregroundStyle(DW.tx3)
            }
        }
        .contentShape(Rectangle())
    }
}
