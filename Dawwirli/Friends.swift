import SwiftUI

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - 👥 الأصدقاء (1.13) — نفس /api/fr/* بالموقع (friends-dw.js)
// صفحة أصدقائي · صفوف الرئيسيّة · تقييم الأصدقاء بصفحة العمل · الرسائل · القوائم المشتركة · تبليغ النشاط من المشغّل
// ═══════════════════════════════════════════════════════════════════════════

struct FrUser: Hashable, Identifiable {
    var u: String
    var n: String
    /// 1.14: مسار الصورة /api/fr/img/… (فاضي ⇒ دائرة الحرف)
    var av: String = ""
    var id: String { u }
    var shown: String { n.isEmpty ? u : n }
    var initial: String {
        let t = shown.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? "؟" : String(t.prefix(1))
    }
}
struct FrPerson: Hashable, Identifiable {
    var who: FrUser
    var at: Double
    var mutual: Int
    var id: String { who.u }
}
struct FrSettings: Equatable {
    var act = "f"
    var req = "a"
    var live = 0
}
struct FrState {
    var me = FrUser(u: "", n: "")
    var code = ""
    var set = FrSettings()
    var friends: [FrPerson] = []
    var inc: [FrPerson] = []
    var out: [FrPerson] = []
    var blocked: [FrPerson] = []
    /// 1.14: غلافي + الكتم (ms، 0 = مو مكتوم)
    var cv = ""
    var muted: Double = 0
}
/// عمل (فيلم/مسلسل) مثل ما يرسله السيرفر: kind · id · name · poster
struct FrCard: Hashable {
    var kind: String
    var tid: String
    var name: String
    var poster: String
    var title: String { Api.clean(name) }
    /// المزوّد ما يرسل الامتداد ⇒ mp4 افتراضيّ (نفس Api.item)
    var item: Item { Item(id: tid, kind: kind == "series" ? "series" : "movie", name: name, poster: poster, ext: "mp4") }
    var json: J { ["kind": kind == "series" ? "series" : "movie", "id": tid, "name": name, "poster": poster] }
}
struct FrWho: Hashable {
    var user: FrUser
    var ev: String
    var sub: String
    var at: Double
}
struct FrFeedItem: Identifiable, Hashable {
    var k: String
    var card: FrCard
    var at: Double
    var who: [FrWho]
    var id: String { k }
}
struct FrLive: Identifiable, Hashable {
    var who: FrUser
    var k: String
    var card: FrCard
    var sub: String
    var at: Double
    var id: String { who.u + "|" + k }
}
struct FrListItem: Identifiable, Hashable {
    var k: String
    var card: FrCard
    var by: FrUser?
    var at: Double
    var id: String { k }
}
struct FrList: Identifiable, Hashable {
    var id: Int
    var name: String
    var own: Bool
    var members: [FrUser]
    var n: Int
    var items: [FrListItem]
}
struct FrFeed {
    var items: [FrFeedItem] = []
    var live: [FrLive] = []
    var lists: [FrList] = []
    var unread = 0
    var friends = 0
    var inN = 0
}
struct FrRate: Identifiable, Hashable {
    var who: FrUser
    var r: Int
    var note: String
    var spoil: Bool
    var at: Double
    var id: String { who.u }
}
struct FrMine: Equatable {
    var r: Int
    var note: String
    var spoil: Bool
}
struct FrTitle {
    var mine: FrMine? = nil
    var rates: [FrRate] = []
    var avg: Double = 0
    var seen: [FrWho] = []
    var friends = 0
}
struct FrMsg: Identifiable, Equatable {
    var id: Int
    var me: Bool
    var body: String
    var card: FrCard?
    var spoil: Bool
    var rx: String
    var at: Double
    var rd: Bool
}
struct FrLast: Hashable {
    var me: Bool
    var body: String
    var card: Bool
    var spoil: Bool
    var at: Double
}
struct FrInboxRow: Identifiable, Hashable {
    var who: FrUser
    var last: FrLast?
    var unread: Int
    var id: String { who.u }
}

// MARK: - النداءات + التحويل
@MainActor
enum Fr {
    /// نفس قائمة السيرفر بالضبط (❤️ بيها U+FE0F)
    static let rx: [String] = ["😂", "🔥", "😭", "👍", "❤️", "😮"]

    /// POST /api/fr/<p> مع رمز الحساب — يرجّع رمز الحالة والجسم حتى لو خطأ (401/400/429)
    static func call(_ p: String, _ body: J = [:]) async -> (Int, J) {
        let t = Account.shared.token
        if t.isEmpty { return (401, ["error": "login_required"]) }
        var b = body
        b["token"] = t
        guard let u = URL(string: Cfg.base + "/api/fr/" + p), let data = try? JSONSerialization.data(withJSONObject: b) else { return (0, [:]) }
        var r = URLRequest(url: u)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = data
        guard let res = try? await Api.session.data(for: r), let h = res.1 as? HTTPURLResponse else { return (0, [:]) }
        let j = ((try? JSONSerialization.jsonObject(with: res.0)) as? J) ?? [:]
        return (h.statusCode, j)
    }

    // ── أدوات القراءة (الأرقام والـ0/1 تجي NSNumber)
    static func num(_ o: J, _ k: String) -> Double { (o[k] as? NSNumber)?.doubleValue ?? 0 }
    static func int(_ o: J, _ k: String) -> Int { (o[k] as? NSNumber)?.intValue ?? 0 }
    static func flag(_ o: J, _ k: String) -> Bool { (o[k] as? NSNumber)?.boolValue ?? false }
    static func user(_ a: Any?) -> FrUser {
        let o = (a as? J) ?? [:]
        return FrUser(u: Api.str(o, "u"), n: Api.str(o, "n"), av: Api.str(o, "av"))
    }
    static func optUser(_ a: Any?) -> FrUser? {
        guard let o = a as? J else { return nil }
        return user(o)
    }
    static func persons(_ a: Any?) -> [FrPerson] {
        let arr = (a as? [J]) ?? []
        return arr.map { (o: J) -> FrPerson in
            let at = num(o, "since") > 0 ? num(o, "since") : num(o, "at")
            return FrPerson(who: user(o), at: at, mutual: int(o, "mutual"))
        }
    }
    static func card(_ a: Any?) -> FrCard? {
        guard let o = a as? J else { return nil }
        let id = Api.str(o, "id")
        if id.isEmpty { return nil }
        return FrCard(kind: Api.str(o, "kind"), tid: id, name: Api.str(o, "name"), poster: Api.str(o, "poster"))
    }
    static func settings(_ a: Any?) -> FrSettings {
        let st = (a as? J) ?? [:]
        let act = Api.str(st, "act"), req = Api.str(st, "req")
        return FrSettings(act: act.isEmpty ? "f" : act, req: req.isEmpty ? "a" : req, live: int(st, "live"))
    }
    static func parseState(_ d: J) -> FrState {
        var s = FrState()
        s.me = user(d["me"])
        s.code = Api.str(d, "code")
        s.set = settings(d["set"])
        s.friends = persons(d["friends"])
        s.inc = persons(d["in"])
        s.out = persons(d["out"])
        s.blocked = persons(d["blocked"])
        s.cv = Api.str(d, "cv")
        s.muted = num(d, "muted")
        return s
    }
    static func list(_ o: J) -> FrList {
        let raw = (o["items"] as? [J]) ?? []
        let items: [FrListItem] = raw.compactMap { (x: J) -> FrListItem? in
            guard let c = card(x) else { return nil }
            return FrListItem(k: Api.str(x, "k"), card: c, by: optUser(x["by"]), at: num(x, "at"))
        }
        let mem: [FrUser] = ((o["members"] as? [J]) ?? []).map { (m: J) -> FrUser in user(m) }
        return FrList(id: int(o, "id"), name: Api.str(o, "name"), own: flag(o, "own"), members: mem, n: int(o, "n"), items: items)
    }
    static func lists(_ a: Any?) -> [FrList] { ((a as? [J]) ?? []).map { (o: J) -> FrList in list(o) } }
    static func parseFeed(_ d: J) -> FrFeed {
        var f = FrFeed()
        f.items = ((d["items"] as? [J]) ?? []).compactMap { (g: J) -> FrFeedItem? in
            guard let c = card(g) else { return nil }
            let who: [FrWho] = ((g["who"] as? [J]) ?? []).map { (w: J) -> FrWho in
                FrWho(user: user(w), ev: Api.str(w, "ev"), sub: Api.str(w, "sub"), at: num(w, "at"))
            }
            if who.isEmpty { return nil }
            return FrFeedItem(k: Api.str(g, "k"), card: c, at: num(g, "at"), who: who)
        }
        f.live = ((d["live"] as? [J]) ?? []).compactMap { (x: J) -> FrLive? in
            guard let c = card(x) else { return nil }
            return FrLive(who: user(x["who"]), k: Api.str(x, "k"), card: c, sub: Api.str(x, "sub"), at: num(x, "at"))
        }
        f.lists = lists(d["lists"]).filter { !$0.items.isEmpty }
        f.unread = int(d, "unread")
        f.friends = int(d, "friends")
        f.inN = int(d, "inN")
        return f
    }
    static func parseTitle(_ d: J) -> FrTitle {
        var t = FrTitle()
        if let m = d["mine"] as? J { t.mine = FrMine(r: int(m, "r"), note: Api.str(m, "note"), spoil: flag(m, "spoil")) }
        t.rates = ((d["rates"] as? [J]) ?? []).map { (x: J) -> FrRate in
            FrRate(who: user(x["who"]), r: int(x, "r"), note: Api.str(x, "note"), spoil: flag(x, "spoil"), at: num(x, "at"))
        }
        t.avg = num(d, "avg")
        t.seen = ((d["seen"] as? [J]) ?? []).map { (x: J) -> FrWho in
            FrWho(user: user(x["who"]), ev: Api.str(x, "ev"), sub: Api.str(x, "sub"), at: num(x, "at"))
        }
        t.friends = int(d, "friends")
        return t
    }
    static func msg(_ o: J) -> FrMsg {
        FrMsg(id: int(o, "id"), me: flag(o, "me"), body: Api.str(o, "body"), card: card(o["card"]), spoil: flag(o, "spoil"),
              rx: Api.str(o, "rx"), at: num(o, "at"), rd: flag(o, "rd"))
    }
    static func parseInbox(_ d: J) -> [FrInboxRow] {
        ((d["rows"] as? [J]) ?? []).map { (x: J) -> FrInboxRow in
            var last: FrLast? = nil
            if let l = x["last"] as? J {
                // بالصندوق: card = true/false (مو كائن)
                last = FrLast(me: flag(l, "me"), body: Api.str(l, "body"), card: flag(l, "card"), spoil: flag(l, "spoil"), at: num(l, "at"))
            }
            return FrInboxRow(who: user(x["who"]), last: last, unread: int(x, "unread"))
        }
    }

    // ── نصوص
    static func arStr(_ s: String) -> String {
        let d: [Character] = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"]
        let out: [Character] = s.map { (c: Character) -> Character in
            if let v = c.wholeNumberValue, c.isASCII { return d[v] }
            return c
        }
        return String(out)
    }
    static func ar(_ n: Int) -> String { arStr(String(n)) }
    static func avgText(_ a: Double) -> String {
        if a == a.rounded() { return ar(Int(a)) }
        return arStr(String(format: "%.1f", a)).replacingOccurrences(of: ".", with: "٫")
    }
    static func ago(_ t: Double) -> String {
        let m = Int(((Date().timeIntervalSince1970 * 1000 - t) / 60000).rounded())
        if m < 2 { return "هسّه" }
        if m < 60 { return "قبل " + ar(m) + " دقيقة" }
        let h = Int((Double(m) / 60).rounded())
        if h < 24 { return "قبل " + ar(h) + " ساعة" }
        let d = Int((Double(h) / 24).rounded())
        return d == 1 ? "أمس" : "قبل " + ar(d) + " أيّام"
    }
    static func err(_ j: J) -> String {
        switch Api.str(j, "error") {
        case "not_found": return "ما لكينا هالكود أو الاسم."
        case "closed": return "هالشخص يستقبل طلبات بالكود بس. اطلب منه كوده."
        case "slow_down": return "وصلت حدّ الطلبات اليوم. جرّب باچر."
        case "muted": return mutedText(num(j, "until"))
        case "login_required": return "ادخل لحسابك أوّل."
        default: return "ما صار، جرّب مرّة ثانية."
        }
    }
    /// «فلان خلّصه · قبل ساعة» أو «٣ من أصدقائك شافوه»
    static func actSub(_ g: FrFeedItem) -> String {
        guard let f = g.who.first else { return "" }
        if g.who.count > 1 { return ar(g.who.count) + " من أصدقائك شافوه" }
        let verb = f.ev == "d" ? "خلّصه" : (f.sub.isEmpty ? "يتفرّج عليه" : "وصل " + arStr(f.sub))
        return f.user.shown + " " + verb + " · " + ago(f.at)
    }
    static func seenText(_ s: [FrWho]) -> String {
        var t = s.prefix(2).map { $0.user.shown }.joined(separator: " و")
        if s.count > 2 { t += " و" + ar(s.count - 2) + " غيرهم" }
        if s.count == 1 { t += s[0].ev == "d" ? " شافه" : " يتفرّج عليه" } else { t += " شافوه" }
        return t
    }
    /// رابط «شاهد ويّا صديق» داخل الرسالة: #/w/CODE
    static func invite(_ s: String) -> String? {
        guard let r = s.range(of: "#/w/[A-Za-z0-9]{6}\\b", options: .regularExpression) else { return nil }
        return String(s[r].dropFirst(4)).uppercased()
    }
    static func validId(_ id: String) -> Bool { id.range(of: "^[A-Za-z0-9~_.:-]{1,40}$", options: .regularExpression) != nil }

    // ── لون الصورة الرمزيّة (نفس hash الموقع: h*31 + charCode بـ uint32)
    static let colors: [UInt32] = [0xE2445C, 0xF5A524, 0x3DDC84, 0x4EA8FF, 0xB48CFF, 0xFF7FA0, 0x2EC4B6, 0xE8E1D3]
    static func color(_ u: String) -> Color {
        var h: UInt32 = 0
        for c in u.utf16 { h = h &* 31 &+ UInt32(c) }
        return Color(hex: colors[Int(h % UInt32(colors.count))])
    }

    // ── ١ النشاط: من مسار حفظ «أكمل المشاهدة» بالمشغّل (PlayerVC.save) — مرّة كلّ ٩٠ث لكلّ عمل، و«خلّصه» مرّة وحدة
    private static var lastW: [String: Double] = [:]
    private static var doneSent: Set<String> = []
    /// last = آخر حلقة بالطابور (للمسلسل «خلّصه» بس عند آخر حلقة)
    static func report(_ m: Media, t: Double, d: Double, ended: Bool, last: Bool) {
        guard Account.shared.signedIn, d > 0, t.isFinite, d.isFinite else { return }
        let ser = m.kind == "series"
        let tid = ser ? m.card.id : m.id
        guard validId(tid) else { return }
        let key = (ser ? "series:" : "movie:") + tid
        let mk = m.kind + ":" + m.id
        var sub = ""
        if ser, let e = m.episode { sub = "م" + ar(m.season ?? 1) + " ح" + ar(e) }
        var body: J = ["kind": ser ? "series" : "movie", "id": tid, "name": m.card.name.isEmpty ? m.title : m.card.name, "poster": m.card.poster, "sub": sub]
        if doneSent.contains(mk) { return }
        if (ended || t / d >= 0.8) && (!ser || last) {
            doneSent.insert(mk)
            body["ev"] = "d"
            let payload = body
            Task { _ = await Fr.call("act", payload) }
            return
        }
        let now = Date().timeIntervalSince1970
        if let l = lastW[key], now - l < 90 { return }
        lastW[key] = now
        body["ev"] = "w"
        let payload = body
        Task { _ = await Fr.call("act", payload) }
    }
}

// MARK: - مخزن الخلاصة (الرئيسيّة + العدّادات)
@MainActor
final class FrHub: ObservableObject {
    static let shared = FrHub()
    @Published var feed: FrFeed? = nil
    private var feedAt: Date? = nil
    private var feedTok = ""
    /// نفس الموقع: كاش ٦٠ث، والتعديلات تمسحه
    func loadFeed(force: Bool = false) async {
        let t = Account.shared.token
        if t.isEmpty { feed = nil; feedTok = ""; return }
        if !force, feedTok == t, let a = feedAt, Date().timeIntervalSince(a) < 60 { return }
        let (s, j) = await Fr.call("feed")
        if s == 200 { feed = Fr.parseFeed(j); feedAt = Date(); feedTok = t }
        else if s == 401 { feed = nil }
    }
    func invalidate() { feedAt = nil }
    var badge: Int { (feed?.inN ?? 0) + (feed?.unread ?? 0) }
    /// 1.14: العدّادات من الحلقة الفوريّة (wait)
    func setCounts(unread: Int, inN: Int) {
        if let f = feed, f.unread == unread, f.inN == inN { return }
        var f = feed ?? FrFeed()
        f.unread = unread
        f.inN = inN
        feed = f
    }
}

// MARK: - مكوّنات صغيرة
struct FrAvatar: View {
    let user: FrUser
    var size: CGFloat = 34
    var body: some View {
        ZStack {
            if let url = Fr.picURL(user.av) {
                Circle().fill(DW.s2)
                Img(url: url).frame(width: size, height: size).clipShape(Circle())
            } else {
                Circle().fill(Fr.color(user.u))
                Text(user.initial)
                    .font(.system(size: size * 0.44, weight: .bold))
                    .foregroundStyle(DW.bg)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .overlay(Circle().stroke(DW.bg, lineWidth: size > 28 ? 2 : 1.5))
    }
}

/// صور رمزيّة متراكبة
struct FrAvatarStack: View {
    let users: [FrUser]
    var size: CGFloat = 24
    var body: some View {
        HStack(spacing: -8) {
            ForEach(Array(users.prefix(4).enumerated()), id: \.offset) { _, u in FrAvatar(user: u, size: size) }
        }
    }
}

struct FrBtn: View {
    let title: String
    var primary = false
    var red = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.cairo(13, .bold)).lineLimit(1)
                .foregroundStyle(primary ? DW.onAm : (red ? Color(hex: 0xFF8D9E) : DW.tx))
                .padding(.horizontal, 13).frame(height: 36)
                .background(primary ? AnyShapeStyle(DW.am) : AnyShapeStyle(DW.s2), in: Capsule())
        }.buttonStyle(.plain)
    }
}

/// بطاقة قسم بصفحة أصدقائي
struct FrBox<C: View>: View {
    let title: String
    var count: Int? = nil
    @ViewBuilder let content: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title).font(.cairo(17, .heavy)).foregroundStyle(DW.tx)
                if let c = count { Text(Fr.ar(c)).font(.cairo(15)).foregroundStyle(DW.tx3) }
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DW.s1, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(white: 1, opacity: 0.07)))
    }
}

/// شخص: صورة رمزيّة + الاسم + @user · ملاحظة + أزرار
struct FrPersonRow<B: View>: View {
    let user: FrUser
    var note: String = ""
    /// 1.14: الصورة والاسم يفتحون الملفّ
    var link = true
    @ViewBuilder let buttons: () -> B
    var body: some View {
        HStack(spacing: 12) {
            if link {
                NavigationLink(value: Dest.frProfile(user: user.u)) { info }.buttonStyle(.plain)
            } else {
                info
            }
            Spacer(minLength: 4)
            buttons()
        }
        .padding(.vertical, 7)
    }
    private var info: some View {
        HStack(spacing: 12) {
            FrAvatar(user: user)
            VStack(alignment: .leading, spacing: 1) {
                Text(user.shown).font(.cairo(15, .bold)).foregroundStyle(DW.tx).lineLimit(1)
                Text("@" + user.u + (note.isEmpty ? "" : " · " + note)).font(.cairo(12)).foregroundStyle(DW.tx3).lineLimit(1)
            }
        }
        .contentShape(Rectangle())
    }
}

struct FrHint: View {
    let text: String
    var body: some View {
        Text(text).font(.cairo(12.5)).foregroundStyle(DW.tx3).fixedSize(horizontal: false, vertical: true)
    }
}

/// نصّ حرق: مغبّش لحدّ ما ينضغط
struct FrSpoiler: View {
    let text: String
    let open: Bool
    var color: Color = DW.tx
    let reveal: () -> Void
    var body: some View {
        if open {
            Text(text).font(.cairo(14.5)).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
        } else {
            Text(text).font(.cairo(14.5)).foregroundStyle(color).blur(radius: 7)
                .overlay(
                    Text("حرق، اضغط حتى تشوفه").font(.cairo(12, .bold)).foregroundStyle(DW.tx)
                        .padding(.horizontal, 10).padding(.vertical, 4).background(DW.s2.opacity(0.92), in: Capsule())
                )
                .contentShape(Rectangle())
                .onTapGesture(perform: reveal)
        }
    }
}

/// ٥ نجوم للعرض
struct FrStars: View {
    let n: Int
    var size: CGFloat = 12
    var body: some View {
        HStack(spacing: 1) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: "star.fill").font(.system(size: size)).foregroundStyle(i <= n ? Color(hex: 0xF5C542) : DW.line)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// إشعار صغير أسفل الشاشة يختفي لحاله
struct FrToastMod: ViewModifier {
    @Binding var text: String?
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let t = text {
                Text(t).font(.cairo(14, .bold)).foregroundStyle(DW.tx).multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(DW.s2, in: Capsule())
                    .overlay(Capsule().stroke(Color(white: 1, opacity: 0.12)))
                    .padding(.bottom, 20).padding(.horizontal, 20)
                    .transition(.opacity)
                    .task(id: t) {
                        try? await Task.sleep(nanoseconds: 2_600_000_000)
                        if text == t { withAnimation { text = nil } }
                    }
            }
        }
    }
}
extension View {
    func frToast(_ t: Binding<String?>) -> some View { modifier(FrToastMod(text: t)) }
}

/// للضيف: «ادخل لحسابك» يفتح شاشة الحساب الموجودة
struct FrGuest: View {
    var text = "ادخل لحسابك حتى تضيف أصدقاء."
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.2.fill").font(.system(size: 40)).foregroundStyle(DW.am)
            Text(text).font(.cairo(15)).foregroundStyle(DW.tx2).multilineTextAlignment(.center)
            NavigationLink(value: Dest.account) {
                Text("ادخل أو سوّي حساب").font(.cairo(15, .heavy)).foregroundStyle(DW.onAm)
                    .frame(maxWidth: .infinity).frame(height: 50).background(DW.am, in: Capsule())
            }.buttonStyle(.plain)
        }
        .padding(.top, 40)
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - صفحة أصدقائي
// ═══════════════════════════════════════════════════════════════════════════
struct FrFriendsView: View {
    @StateObject private var acc = Account.shared
    @StateObject private var hub = FrHub.shared
    @StateObject private var pulse = FrPulse.shared
    @State private var st: FrState? = nil
    @State private var failed = false
    @State private var toast: String? = nil
    @State private var lists: [FrList] = []
    @State private var ask: FrAsk? = nil
    @State private var pic: FrPicKind? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("صداقة من الطرفين: ترسل طلب، وإذا وافق تشوفون شنو يتفرّج واحدكم الثاني.")
                    .font(.cairo(13)).foregroundStyle(DW.tx2).fixedSize(horizontal: false, vertical: true)
                if !acc.signedIn {
                    FrGuest()
                } else if let s = st {
                    FrFriendsContent(s: s, lists: lists, unread: hub.feed?.unread ?? 0,
                                     onAct: { p, u, ok in act(p, u, ok) },
                                     onReport: { u in askReport(u) },
                                     onNewCode: newCode,
                                     onRemove: { u in askRemove(u) }, onBlock: { u in askBlock(u) },
                                     setAct: setAct, setLive: setLive, setReq: setReq,
                                     onPic: { k in pic = FrPicKind(id: k) },
                                     onPicDel: { k in askPicDel(k) },
                                     refresh: { await refresh() },
                                     toast: { t in show(t) })
                } else if failed {
                    Text("ما كدرنا نجيب أصدقاءك هسّه. جرّب بعد شوية.").font(.cairo(14)).foregroundStyle(DW.tx2).padding(.top, 30)
                } else {
                    ProgressView().tint(DW.am).frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding(16)
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("أصدقائي").navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
        .frToast($toast)
        .task(id: acc.token) { await load() }
        .refreshable { await load() }
        .onChange(of: pulse.reqTick) { _ in Task { await refresh() } }
        .confirmationDialog(ask?.title ?? "", isPresented: Binding(get: { ask != nil }, set: { if !$0 { ask = nil } }), titleVisibility: .visible, presenting: ask) { a in
            Button(a.btn, role: .destructive) { a.run() }
        }
        .sheet(item: $pic) { k in
            FrPicSheet(kind: k.id) { t, ok in
                show(t)
                if ok { Task { await refresh() } }
            }
            .environment(\.layoutDirection, .rightToLeft)
        }
    }

    private func load() async {
        guard acc.signedIn else { st = nil; return }
        let (s, j) = await Fr.call("state")
        if s == 200 {
            let ns = Fr.parseState(j)
            st = ns; failed = false
            if !ns.friends.isEmpty {
                let (ls, lj) = await Fr.call("lists")
                if ls == 200 { lists = Fr.lists(lj["lists"]) }
                await hub.loadFeed(force: true)
            } else { lists = [] }
        } else if st == nil { failed = true }
    }
    private func refresh() async {
        hub.invalidate()
        await load()
    }
    private func show(_ t: String) { withAnimation { toast = t } }

    private func askRemove(_ u: FrUser) {
        ask = FrAsk(title: "تلغي الصداقة؟ ما يوصله إشعار.", btn: "ألغِ الصداقة") { act("remove", u, nil) }
    }
    private func askBlock(_ u: FrUser) {
        ask = FrAsk(title: "تحظره؟ تنمسح الصداقة وما يكدر يرسلّك طلب ولا يشوف نشاطك.", btn: "احظر") { act("block", u, nil) }
    }
    private func askReport(_ u: FrUser) {
        ask = FrAsk(title: "تبلّغ عن هالطلب؟ ينرفض، واللي يوصله ٣ بلاغات ينكتم أسبوع عن إرسال الطلبات.", btn: "بلّغ") { act("answer", u, 0, rep: true) }
    }
    private func askPicDel(_ k: String) {
        let t = k == "cv" ? "تشيل الغلاف؟" : "تشيل صورتك؟ ترجع الدائرة بالحرف الأوّل."
        ask = FrAsk(title: t, btn: k == "cv" ? "شيل الغلاف" : "شيل الصورة") { picDel(k) }
    }
    /// answer / cancel / remove / block / unblock
    private func act(_ p: String, _ u: FrUser, _ ok: Int?, rep: Bool = false) {
        var b: J = ["user": u.u]
        if let ok { b["ok"] = ok }
        if rep { b["rep"] = 1 }
        Task {
            let (s, j) = await Fr.call(p, b)
            if s != 200 { show(Fr.err(j)); return }
            if p == "answer" {
                let t: String = ok == 1 ? "صرتوا أصدقاء 🎉" : (rep ? "وصل البلاغ وانرفض الطلب" : "انرفض الطلب")
                show(t)
            }
            await refresh()
        }
    }
    private func picDel(_ k: String) {
        Task {
            let (s, _) = await Fr.call("pic", ["kind": k, "data": NSNull()])
            if s != 200 { show("ما انشالت"); return }
            show(k == "cv" ? "انشال الغلاف" : "انشالت الصورة")
            await refresh()
        }
    }
    private func newCode() {
        Task {
            let (s, j) = await Fr.call("code")
            if s != 200 { show(Fr.err(j)); return }
            show("كود جديد. القديم بطل يشتغل.")
            await load()
        }
    }
    private func setAct(_ v: Bool) {
        let a = v ? "f" : "n"
        st?.set.act = a
        saveSet(["act": a])
    }
    private func setLive(_ v: Bool) {
        let l = v ? 1 : 0
        st?.set.live = l
        saveSet(["live": l])
    }
    private func setReq(_ v: String) {
        st?.set.req = v
        saveSet(["req": v])
    }
    /// live لازم رقم 0/1 (السيرفر يتجاهل true/false)
    private func saveSet(_ body: J) {
        Task {
            let (s, j) = await Fr.call("settings", body)
            if s == 200 { st?.set = Fr.settings(j["set"]) } else { show("ما انحفظ") }
        }
    }
}

/// محتوى الصفحة (مقسوم حتى المترجم ما يتعب)
struct FrFriendsContent: View {
    let s: FrState
    let lists: [FrList]
    let unread: Int
    let onAct: (String, FrUser, Int?) -> Void
    let onReport: (FrUser) -> Void
    let onNewCode: () -> Void
    let onRemove: (FrUser) -> Void
    let onBlock: (FrUser) -> Void
    let setAct: (Bool) -> Void
    let setLive: (Bool) -> Void
    let setReq: (String) -> Void
    let onPic: (String) -> Void
    let onPicDel: (String) -> Void
    let refresh: () async -> Void
    let toast: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FrMyCard(s: s, onPic: onPic, onDel: onPicDel)
            if s.muted > Date().timeIntervalSince1970 * 1000 { mutedBox }
            FrSearchBox(refresh: refresh, toast: toast)
            if !s.friends.isEmpty { inboxLink }
            if !s.inc.isEmpty { incoming }
            codeBox
            friendsBox
            if !s.friends.isEmpty { listsBox }
            if !s.out.isEmpty { outgoing }
            FrPrivacyBox(set: s.set, setAct: setAct, setLive: setLive, setReq: setReq)
            if !s.blocked.isEmpty { blockedBox }
        }
    }

    private var mutedBox: some View {
        Text("🔇 ما تكدر ترسل طلبات صداقة لحدّ " + Fr.dateAr(s.muted) + "، لأنّ ٣ أشخاص بلّغوا على طلباتك.")
            .font(.cairo(13.5, .semibold)).foregroundStyle(Color(hex: 0xFF8D9E)).fixedSize(horizontal: false, vertical: true)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(DW.am.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(DW.am.opacity(0.35)))
    }

    private var inboxLink: some View {
        NavigationLink(value: Dest.frInbox) {
            HStack(spacing: 12) {
                FrAvatar(user: FrUser(u: "m", n: "✉"))
                VStack(alignment: .leading, spacing: 1) {
                    Text("الرسائل").font(.cairo(15, .bold)).foregroundStyle(DW.tx)
                    Text("راسل أصدقاءك وارسلوا أفلام لبعض").font(.cairo(12)).foregroundStyle(DW.tx3).lineLimit(1)
                }
                Spacer()
                if unread > 0 { FrBadge(n: unread) }
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold)).foregroundStyle(DW.tx3)
            }
            .padding(14)
            .background(DW.s1, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(white: 1, opacity: 0.07)))
        }.buttonStyle(.plain)
    }

    private var incoming: some View {
        FrBox(title: "طلبات الصداقة", count: s.inc.count) {
            ForEach(s.inc) { p in
                FrPersonRow(user: p.who, note: p.mutual > 0 ? Fr.ar(p.mutual) + " أصدقاء مشتركين" : Fr.ago(p.at)) {
                    HStack(spacing: 5) {
                        FrBtn(title: "اقبل", primary: true) { onAct("answer", p.who, 1) }
                        FrBtn(title: "ارفض") { onAct("answer", p.who, 0) }
                        FrBtn(title: "بلّغ", red: true) { onReport(p.who) }
                    }
                }
            }
            FrHint(text: "الرفض ما يوصل للطرف الثاني. اللي يوصله ٣ بلاغات ينكتم أسبوع عن إرسال الطلبات.")
        }
    }

    private var codeBox: some View {
        FrBox(title: "كودك") {
            FrCodeRow(code: s.code, onNewCode: onNewCode)
        }
    }

    private var friendsBox: some View {
        FrBox(title: "أصدقائي", count: s.friends.count) {
            if s.friends.isEmpty {
                Text("بعدك ما عندك أصدقاء. شارك كودك ويّاهم.").font(.cairo(13.5)).foregroundStyle(DW.tx2)
            }
            ForEach(s.friends) { p in
                FrPersonRow(user: p.who, note: "من " + Fr.ago(p.at).replacingOccurrences(of: "قبل ", with: "")) {
                    HStack(spacing: 6) {
                        NavigationLink(value: Dest.frThread(user: p.who.u, name: p.who.shown)) {
                            Text("راسله").font(.cairo(13, .bold)).foregroundStyle(DW.tx)
                                .padding(.horizontal, 13).frame(height: 36).background(DW.s2, in: Capsule())
                        }.buttonStyle(.plain)
                        Menu {
                            Button { onRemove(p.who) } label: { Label("ألغِ الصداقة", systemImage: "person.badge.minus") }
                            Button(role: .destructive) { onBlock(p.who) } label: { Label("احظر", systemImage: "hand.raised.fill") }
                        } label: {
                            Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold)).foregroundStyle(DW.tx)
                                .frame(width: 36, height: 36).background(DW.s2, in: Circle())
                        }
                    }
                }
            }
        }
    }

    private var listsBox: some View {
        FrBox(title: "القوائم المشتركة") {
            if lists.isEmpty {
                Text("ما عندك قوائم مشتركة بعد.").font(.cairo(13.5)).foregroundStyle(DW.tx2)
            }
            ForEach(lists) { l in
                NavigationLink(value: Dest.frList(id: l.id)) { FrListLine(list: l) }.buttonStyle(.plain)
            }
            FrHint(text: "تسوّي قائمة من صفحة أيّ فيلم: «ضيفه لقائمة مشتركة».")
        }
    }

    private var outgoing: some View {
        FrBox(title: "طلبات أرسلتها") {
            ForEach(s.out) { p in
                FrPersonRow(user: p.who, note: "بالانتظار") {
                    FrBtn(title: "ألغِ") { onAct("cancel", p.who, nil) }
                }
            }
        }
    }

    private var blockedBox: some View {
        FrBox(title: "المحظورين") {
            ForEach(s.blocked) { p in
                FrPersonRow(user: p.who, link: false) {
                    FrBtn(title: "فكّ الحظر") { onAct("unblock", p.who, nil) }
                }
            }
        }
    }
}

struct FrBadge: View {
    let n: Int
    var body: some View {
        Text(n > 99 ? "99+" : Fr.ar(n)).font(.system(size: 11.5, weight: .bold)).foregroundStyle(DW.onAm)
            .padding(.horizontal, 7).padding(.vertical, 1).background(DW.am, in: Capsule())
    }
}

/// كودي + شارك رابطك + كود جديد
struct FrCodeRow: View {
    let code: String
    let onNewCode: () -> Void
    private var link: String { Cfg.base + "/#/add/" + code }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("كودك").font(.cairo(12.5)).foregroundStyle(DW.tx3)
                    Text(code).font(.system(size: 28, weight: .heavy, design: .monospaced)).foregroundStyle(DW.am)
                        .environment(\.layoutDirection, .leftToRight)
                        .textSelection(.enabled)
                }
                Spacer(minLength: 4)
                if let u = URL(string: link) {
                    ShareLink(item: u, message: Text("ضيفني صديق بدورلي حتى نشوف شنو نتفرّج: " + link)) {
                        Text("شارك رابطك").font(.cairo(13, .bold)).foregroundStyle(DW.onAm)
                            .padding(.horizontal, 13).frame(height: 36).background(DW.am, in: Capsule())
                    }.buttonStyle(.plain)
                }
                FrBtn(title: "كود جديد", action: onNewCode)
            }
            Text(link).font(.system(size: 12)).foregroundStyle(DW.tx3).lineLimit(1).truncationMode(.middle)
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}

/// الخصوصيّة: النشاط · يتفرّج هسّه · منو يكدر يرسل طلب
struct FrPrivacyBox: View {
    let set: FrSettings
    let setAct: (Bool) -> Void
    let setLive: (Bool) -> Void
    let setReq: (String) -> Void
    var body: some View {
        FrBox(title: "الخصوصيّة") {
            Toggle(isOn: Binding(get: { set.act == "f" }, set: { setAct($0) })) {
                label("أصدقائي يشوفون شنو أتفرّج", "اللي تكمله واللي تخلّصه، لأصدقائك بس")
            }.tint(DW.am)
            Toggle(isOn: Binding(get: { set.live == 1 }, set: { setLive($0) })) {
                label("«يتفرّج هسّه»", "أصدقاؤك يشوفون اللي تتفرّجه بهاللحظة")
            }.tint(DW.am).padding(.top, 6)
            label("منو يكدر يرسلّي طلب", "الكود يشتغل دائمًا").padding(.top, 10)
            Picker("", selection: Binding(get: { set.req }, set: { setReq($0) })) {
                Text("الكلّ").tag("a")
                Text("أصدقاء الأصدقاء").tag("ff")
                Text("محّد").tag("n")
            }.pickerStyle(.segmented)
        }
    }
    private func label(_ t: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(t).font(.cairo(14.5, .bold)).foregroundStyle(DW.tx)
            Text(sub).font(.cairo(12)).foregroundStyle(DW.tx3)
        }
    }
}

/// سطر قائمة مشتركة: الاسم + عدد الأعمال + الأعضاء
struct FrListLine: View {
    let list: FrList
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(list.name).font(.cairo(15, .bold)).foregroundStyle(DW.tx)
            Text(Fr.ar(list.n) + " عمل · " + list.members.map { $0.shown }.joined(separator: "، ")).font(.cairo(12)).foregroundStyle(DW.tx3).lineLimit(1)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DW.s2, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - الرئيسيّة: ملاحظات + «يتفرّجون هسّه» + «أصدقاؤك يتفرّجون» + القوائم المشتركة
// ═══════════════════════════════════════════════════════════════════════════
struct FrHomeRows: View {
    @StateObject private var hub = FrHub.shared
    @StateObject private var acc = Account.shared
    var body: some View {
        if acc.signedIn, let f = hub.feed, f.friends > 0 || f.inN > 0 {
            VStack(alignment: .leading, spacing: 0) {
                if f.inN > 0 {
                    FrNote(mark: "+", text: "عندك " + Fr.ar(f.inN) + " " + (f.inN == 1 ? "طلب صداقة" : "طلبات صداقة"), go: "شوفها", dest: .friends)
                }
                if f.friends > 0 {
                    if f.unread > 0 {
                        FrNote(mark: "✉", text: "عندك " + Fr.ar(f.unread) + " " + (f.unread == 1 ? "رسالة جديدة" : "رسائل جديدة") + " من أصدقائك", go: "افتح", dest: .frInbox)
                    }
                    if !f.live.isEmpty { FrLiveRow(live: f.live) }
                    if !f.items.isEmpty { FrActivityRow(items: f.items) }
                    ForEach(f.lists) { l in FrSharedRow(list: l, me: acc.user) }
                }
            }
        }
    }
}

struct FrNote: View {
    let mark: String
    let text: String
    let go: String
    let dest: Dest
    var body: some View {
        NavigationLink(value: dest) {
            HStack(spacing: 12) {
                FrAvatar(user: FrUser(u: mark == "+" ? "r" : "m", n: mark))
                Text(text).font(.cairo(14.5, .semibold)).foregroundStyle(DW.tx).lineLimit(2)
                Spacer(minLength: 4)
                Text(go).font(.cairo(13.5, .bold)).foregroundStyle(DW.am)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(DW.s1, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(DW.line))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.top, 14)
    }
}

/// عنوان صفّ + سطر صغير تحته + «عرض الكلّ»
struct FrRowHeader: View {
    let title: String
    let sub: String
    let dest: Dest
    var all = "أصدقائي"
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.cairo(19, .heavy)).foregroundStyle(DW.tx).lineLimit(1)
                Text(sub).font(.cairo(12)).foregroundStyle(DW.tx3).lineLimit(1)
            }
            Spacer()
            NavigationLink(value: dest) { AllPill(title: all) }.buttonStyle(.plain)
        }
        .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 10)
    }
}

struct FrLiveRow: View {
    let live: [FrLive]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FrRowHeader(title: "يتفرّجون هسّه", sub: "أصدقاؤك اللي يتفرّجون بهاللحظة", dest: .friends)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(live) { x in
                        NavigationLink(value: Dest.item(x.card.item)) { FrLiveCard(x: x) }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 16)
            }
        }
    }
}

struct FrLiveCard: View {
    let x: FrLive
    var body: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 42, height: 62)
                .overlay(Img(url: Api.img(x.card.poster, "w185")))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            FrAvatar(user: x.who)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(x.who.shown).font(.cairo(14, .bold)).foregroundStyle(DW.tx).lineLimit(1)
                    FrLiveDot()
                }
                Text(x.card.title + (x.sub.isEmpty ? "" : " · " + Fr.arStr(x.sub))).font(.cairo(12)).foregroundStyle(DW.tx2).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(width: 250, alignment: .leading)
        .background(DW.s1, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DW.line))
    }
}

/// نقطة خضراء تنبض (تثبت إذا «تقليل الحركة» شغّال)
struct FrLiveDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false
    var body: some View {
        Circle().fill(DW.green).frame(width: 8, height: 8)
            .background(Circle().fill(DW.green.opacity(0.35)).frame(width: 14, height: 14).scaleEffect(reduce ? 1 : (on ? 1.25 : 0.7)).opacity(reduce ? 0.6 : (on ? 0 : 0.8)))
            .onAppear {
                if !reduce { withAnimation(.easeOut(duration: 1.3).repeatForever(autoreverses: false)) { on = true } }
            }
    }
}

struct FrActivityRow: View {
    let items: [FrFeedItem]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FrRowHeader(title: "أصدقاؤك يتفرّجون", sub: "اللي شافه أصدقاؤك هالأيام", dest: .friends)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(items) { g in
                        NavigationLink(value: Dest.item(g.card.item)) {
                            PosterCard(item: g.card.item, sub: Fr.actSub(g))
                                .overlay(alignment: .topTrailing) {
                                    FrAvatarStack(users: g.who.prefix(3).map { $0.user })
                                        .padding(.top, g.card.kind == "series" ? 34 : 8).padding(.trailing, 8)
                                }
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 16).padding(.bottom, 8)
            }
        }
    }
}

struct FrSharedRow: View {
    let list: FrList
    let me: String
    private var withWho: String {
        list.members.filter { $0.u.lowercased() != me.lowercased() }.map { $0.shown }.joined(separator: "، ")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FrRowHeader(title: list.name, sub: "قائمة مشتركة ويّا " + withWho, dest: .frList(id: list.id), all: "عرض الكلّ")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(list.items) { x in
                        NavigationLink(value: Dest.item(x.card.item)) {
                            PosterCard(item: x.card.item, sub: x.by.map { "ضافه " + $0.shown })
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 16).padding(.bottom, 8)
            }
        }
    }
}

/// زرّ الرأس بالرئيسيّة: أصدقائي + عدّاد الطلبات والرسائل
struct FrHomeButton: View {
    @StateObject private var hub = FrHub.shared
    var body: some View {
        NavigationLink(value: Dest.friends) {
            Image(systemName: "person.2.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(DW.tx)
                .frame(width: 36, height: 36).background(.ultraThinMaterial, in: Circle())
                .overlay(alignment: .topTrailing) {
                    if hub.badge > 0 {
                        Text(hub.badge > 9 ? "9+" : Fr.ar(hub.badge)).font(.system(size: 10, weight: .heavy)).foregroundStyle(DW.onAm)
                            .frame(minWidth: 16, minHeight: 16).background(DW.am, in: Circle()).offset(x: 4, y: -3)
                    }
                }
        }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - الرسائل
// ═══════════════════════════════════════════════════════════════════════════
struct FrInboxView: View {
    @StateObject private var acc = Account.shared
    @StateObject private var pulse = FrPulse.shared
    @State private var rows: [FrInboxRow] = []
    @State private var loaded = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("كلّ محادثاتك بمكان واحد.").font(.cairo(13)).foregroundStyle(DW.tx2)
                NavigationLink(value: Dest.bot) { FrBotLine() }.buttonStyle(.plain)
                if !acc.signedIn {
                    FrGuest(text: "ادخل لحسابك، ضيف أصدقاءك، وترسلون أفلام ودعوات مشاهدة لبعض.")
                } else if !loaded {
                    ProgressView().tint(DW.am).frame(maxWidth: .infinity).padding(.top, 60)
                } else if rows.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("تراسل أصدقاءك بس.").font(.cairo(14)).foregroundStyle(DW.tx2)
                        NavigationLink(value: Dest.friends) { Text("ضيف أصدقاء").font(.cairo(14, .bold)).foregroundStyle(DW.am) }.buttonStyle(.plain)
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(rows) { x in
                            NavigationLink(value: Dest.frThread(user: x.who.u, name: x.who.shown)) { FrInboxLine(x: x) }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .background(DW.s1, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(white: 1, opacity: 0.07)))
                }
            }
            .padding(16)
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("الرسائل").navigationBarTitleDisplayMode(.inline)
        .task(id: acc.token) { await load() }
        .refreshable { await load() }
        .onChange(of: pulse.msgTick) { _ in Task { await load() } }
    }
    private func load() async {
        let (s, j) = await Fr.call("inbox")
        if s == 200 { rows = Fr.parseInbox(j) }
        loaded = true
    }
}

/// «مساعد دورلي» مثبّت أوّل الصندوق (نفس الموقع): يفتح المساعد الموجود
struct FrBotLine: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(LinearGradient(colors: [DW.am, Color(red: 0.48, green: 0.11, blue: 0.19)], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text("مساعد دورلي").font(.cairo(15, .bold)).foregroundStyle(DW.tx).lineLimit(1)
                Text("يرشّحلك، يحلّ المشاكل، ويوصلك بالدعم").font(.cairo(12.5)).foregroundStyle(DW.tx3).lineLimit(1)
            }
            Spacer(minLength: 4)
            Text("مثبّت").font(.cairo(11.5)).foregroundStyle(DW.tx3)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(LinearGradient(colors: [DW.am.opacity(0.16), DW.s1], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(DW.am.opacity(0.25)))
        .contentShape(Rectangle())
    }
}

struct FrInboxLine: View {
    let x: FrInboxRow
    private var preview: String {
        guard let l = x.last else { return "ابدي المحادثة" }
        var p = ""
        if l.spoil { p = "حرق مخفيّ" }
        else if Fr.invite(l.body) != nil { p = "🎬 دعوة مشاهدة سوا" }
        else if !l.body.isEmpty { p = l.body }
        else if l.card { p = "🎬 أرسل عمل" }
        return (l.me ? "إنت: " : "") + p
    }
    var body: some View {
        HStack(spacing: 12) {
            FrAvatar(user: x.who)
            VStack(alignment: .leading, spacing: 1) {
                Text(x.who.shown).font(.cairo(15, .bold)).foregroundStyle(DW.tx).lineLimit(1)
                Text(preview).font(.cairo(12.5)).foregroundStyle(DW.tx3).lineLimit(1)
            }
            Spacer(minLength: 4)
            if x.unread > 0 { FrBadge(n: x.unread) }
            else if let l = x.last { Text(Fr.ago(l.at)).font(.cairo(11.5)).foregroundStyle(DW.tx3) }
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

/// المحادثة: فقاعات + بطاقات أعمال + حرق + تفاعلات + بلاغ + ✓✓ — 1.14: تتحدّث فورًا من الحلقة الفوريّة، والسحب كلّ ٢٠ث احتياط بس وهي مفتوحة
struct FrThreadView: View {
    let user: String
    let name: String
    @StateObject private var hub = FrHub.shared
    @StateObject private var pulse = FrPulse.shared
    @State private var film = false
    @Environment(\.openURL) private var openURL
    @State private var msgs: [FrMsg] = []
    @State private var who: FrUser? = nil
    @State private var text = ""
    @State private var spoil = false
    @State private var sending = false
    @State private var denied = false
    @State private var loaded = false
    @State private var shown: Set<Int> = []
    @State private var toast: String? = nil
    @State private var reportId: Int? = nil
    @FocusState private var focus: Bool

    private var friend: FrUser { who ?? FrUser(u: user, n: name) }

    var body: some View {
        VStack(spacing: 0) {
            FrChatHeader(user: friend, feed: hub.feed)
            if denied {
                Spacer()
                Text("تكدر تراسل أصدقاءك بس.").font(.cairo(15)).foregroundStyle(DW.tx2)
                Spacer()
            } else {
                messages
                composer
            }
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle(friend.shown).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { titleLink } }
        .hidesTabs()
        .frToast($toast)
        .onAppear { pulse.openThread = user }
        .onDisappear { if pulse.openThread == user { pulse.openThread = "" } }
        .onChange(of: pulse.msgTick) { _ in
            if pulse.lastFrom == user { Task { await load() } }
        }
        .task {
            await hub.loadFeed()
            while !Task.isCancelled {           // كلّ ٢٠ث احتياط (الفوريّ يحدّثها أوّل ما توصل رسالة)
                await load()
                try? await Task.sleep(nanoseconds: 20_000_000_000)
            }
        }
        .sheet(isPresented: $film) { filmSheet }
        .confirmationDialog("تبلّغ عن هالرسالة؟ توصل للإدارة.", isPresented: Binding(get: { reportId != nil }, set: { if !$0 { reportId = nil } }), titleVisibility: .visible, presenting: reportId) { id in
            Button("بلّغ", role: .destructive) { report(id) }
        }
    }

    /// العنوان: صورته + اسمه ⇒ ملفّه
    private var titleLink: some View {
        NavigationLink(value: Dest.frProfile(user: user)) {
            HStack(spacing: 8) {
                FrAvatar(user: friend, size: 30)
                Text(friend.shown).font(.cairo(16, .bold)).foregroundStyle(DW.tx).lineLimit(1)
            }
        }.buttonStyle(.plain)
    }
    /// 🎬 أرسل فلم
    private var filmSheet: some View {
        FrFilmPicker(to: user, name: friend.shown) { t, ok in
            toast = t
            if ok { Task { await load() } }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private var messages: some View {
        ScrollViewReader { sp in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if loaded && msgs.isEmpty {
                        Text("ابدي الحكي. ترسل فيلم من صفحته بزرّ «أرسله لصديق».").font(.cairo(13.5)).foregroundStyle(DW.tx3)
                            .multilineTextAlignment(.center).padding(.top, 40)
                    }
                    ForEach(msgs) { m in
                        FrBubble(m: m, friendName: friend.shown, open: shown.contains(m.id),
                                 reveal: { _ = shown.insert(m.id) },
                                 join: { code in join(code) },
                                 toast: { t in toast = t })
                            .id(m.id)
                            .contextMenu {
                                ForEach(Fr.rx, id: \.self) { x in
                                    Button(m.rx == x ? x + " ✓" : x) { react(m, x) }
                                }
                                if !m.me {
                                    Button(role: .destructive) { reportId = m.id } label: { Label("بلّغ", systemImage: "exclamationmark.bubble") }
                                }
                            }
                    }
                    Color.clear.frame(height: 4).id("end")
                }
                .padding(14)
            }
            .onChange(of: msgs.count) { _ in withAnimation { sp.scrollTo("end", anchor: .bottom) } }
        }
    }

    private var composer: some View {
        HStack(spacing: 8) {
            Button { film = true } label: {
                Text("🎬").font(.system(size: 17))
                    .frame(width: 36, height: 36).background(DW.s2, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("أرسل فلم")
            Button { spoil.toggle() } label: {
                Text("حرق").font(.cairo(12.5, .bold)).foregroundStyle(spoil ? DW.onAm : DW.tx2)
                    .padding(.horizontal, 10).frame(height: 36).background(spoil ? DW.am : DW.s2, in: Capsule())
            }.buttonStyle(.plain)
            TextField("", text: Binding(get: { text }, set: { text = String($0.prefix(800)) }), prompt: Text("اكتب رسالة…").foregroundColor(DW.tx3), axis: .vertical)
                .lineLimit(1...4).font(.cairo(14.5)).foregroundStyle(DW.tx).focused($focus)
                .padding(.horizontal, 14).padding(.vertical, 11).background(DW.s2, in: RoundedRectangle(cornerRadius: 20))
            Button(action: send) {
                Image(systemName: sending ? "hourglass" : "arrow.up").font(.system(size: 16, weight: .bold)).foregroundStyle(DW.onAm)
                    .frame(width: 44, height: 44).background(canSend ? DW.am : DW.am.opacity(0.35), in: Circle())
            }.buttonStyle(.plain).disabled(!canSend)
        }
        .padding(12).background(DW.s1)
    }
    private var canSend: Bool { !sending && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func load() async {
        let (s, j) = await Fr.call("thread", ["user": user])
        if s != 200 {
            if s == 400 || s == 401 { denied = true }
            loaded = true
            return
        }
        denied = false
        if let w = Fr.optUser(j["who"]), !w.u.isEmpty { who = w }
        let list: [FrMsg] = ((j["msgs"] as? [J]) ?? []).map { (o: J) -> FrMsg in Fr.msg(o) }
        if list != msgs { msgs = list }
        loaded = true
        hub.invalidate()      // انقرت ⇒ عدّاد الرئيسيّة يتحدّث
    }
    private func send() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !sending else { return }
        sending = true
        let sp = spoil
        text = ""
        Task {
            let (s, j) = await Fr.call("send", ["user": user, "text": t, "spoil": sp ? 1 : 0])
            sending = false
            if s != 200 {
                text = t
                toast = Api.str(j, "error") == "slow_down" ? "بطّئ شوية" : "ما انرسلت"
                return
            }
            spoil = false
            if let o = j["msg"] as? J {
                let nm = Fr.msg(o)
                if !msgs.contains(where: { $0.id == nm.id }) { msgs.append(nm) }
            }
            await load()
        }
    }
    private func react(_ m: FrMsg, _ x: String) {
        Task {
            _ = await Fr.call("react", ["id": m.id, "rx": x])
            await load()
        }
    }
    private func report(_ id: Int) {
        Task {
            let (s, _) = await Fr.call("report", ["id": id])
            toast = s == 200 ? "وصل البلاغ. تكدر تحظره من «أصدقائي»." : "ما صار، جرّب مرّة ثانية."
        }
    }
    /// التطبيق ما بيه «شاهد ويّا صديق» ⇒ نفتح الغرفة بالموقع
    private func join(_ code: String) {
        if let u = URL(string: Cfg.base + "/#/w/" + code) { openURL(u) }
    }
}

/// رأس المحادثة: حالة الصديق من الخلاصة (يتفرّج هسّه / آخر شي شافه) + «نشوفه سوا؟»
struct FrChatHeader: View {
    let user: FrUser
    let feed: FrFeed?
    private var live: FrLive? { feed?.live.first { $0.who.u == user.u } }
    private var lastSeen: (card: FrCard, at: Double)? {
        guard let f = feed else { return nil }
        var best: (card: FrCard, at: Double)? = nil
        for g in f.items {
            for w in g.who where w.user.u == user.u {
                if best == nil || w.at > (best?.at ?? 0) { best = (card: g.card, at: w.at) }
            }
        }
        return best
    }
    var body: some View {
        if let l = live {
            line(card: l.card) {
                HStack(spacing: 6) {
                    FrLiveDot()
                    Text("يتفرّج هسّه على " + l.card.title + (l.sub.isEmpty ? "" : " · " + Fr.arStr(l.sub)))
                        .font(.cairo(12.5, .semibold)).foregroundStyle(DW.tx2).lineLimit(1)
                }
            }
        } else if let s = lastSeen {
            line(card: s.card) {
                Text("آخر شي شافه: " + s.card.title + " · " + Fr.ago(s.at))
                    .font(.cairo(12.5)).foregroundStyle(DW.tx3).lineLimit(1)
            }
        }
    }
    private func line<C: View>(card: FrCard, @ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 8) {
            c()
            Spacer(minLength: 4)
            NavigationLink(value: Dest.item(card.item)) {
                Text("نشوفه سوا؟").font(.cairo(12, .bold)).foregroundStyle(DW.am)
                    .padding(.horizontal, 10).frame(height: 28).overlay(Capsule().stroke(DW.am.opacity(0.6)))
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(DW.s1)
    }
}

/// فقاعة رسالة
struct FrBubble: View {
    let m: FrMsg
    let friendName: String
    let open: Bool
    let reveal: () -> Void
    let join: (String) -> Void
    var toast: (String) -> Void = { _ in }

    private var code: String? { Fr.invite(m.body) }
    /// النصّ بدون رابط الدعوة
    private var shownBody: String {
        guard code != nil else { return m.body }
        let cleaned = m.body.replacingOccurrences(of: "\\S*#/w/[A-Za-z0-9]{6}\\S*", with: "", options: .regularExpression)
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var meta: String { Fr.ago(m.at) + (m.me ? (m.rd ? " · ✓✓" : " · ✓") : "") }

    var body: some View {
        HStack {
            if m.me { Spacer(minLength: 50) }
            VStack(alignment: .leading, spacing: 6) {
                content
                Text(meta).font(.cairo(10.5)).foregroundStyle(m.me ? DW.onAm.opacity(0.75) : DW.tx3)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(m.me ? AnyShapeStyle(DW.am) : AnyShapeStyle(DW.s2), in: RoundedRectangle(cornerRadius: 18))
            .overlay(alignment: .bottomTrailing) {
                if !m.rx.isEmpty {
                    Text(m.rx).font(.system(size: 15)).padding(4).background(DW.s1, in: Circle()).offset(x: 6, y: 10)
                }
            }
            .padding(.bottom, m.rx.isEmpty ? 0 : 8)
            if !m.me { Spacer(minLength: 50) }
        }
    }

    @ViewBuilder private var content: some View {
        if let c = code {
            if !shownBody.isEmpty { bodyText(shownBody) }
            FrInviteCard(code: c, at: m.at, card: m.card, mine: m.me, friendName: friendName, join: join)
        } else {
            if !m.body.isEmpty { bodyText(m.body) }
            if let c = m.card { FrMsgCard(card: c, mine: m.me, toast: toast) }
        }
    }

    @ViewBuilder private func bodyText(_ t: String) -> some View {
        let col: Color = m.me ? DW.onAm : DW.tx
        if m.spoil {
            FrSpoiler(text: t, open: open, color: col, reveal: reveal)
            Text("حرق 🔥").font(.cairo(10.5)).foregroundStyle(m.me ? DW.onAm.opacity(0.75) : DW.tx3)
        } else {
            Text(t).font(.cairo(14.5)).foregroundStyle(col).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// بطاقة عمل داخل الرسالة: بوستر + اسم + «▶ افتحه» + 1.14 «＋ قائمتي»
struct FrMsgCard: View {
    let card: FrCard
    let mine: Bool
    var toast: (String) -> Void = { _ in }
    @ObservedObject private var store = Store.shared
    var body: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 46, height: 68)
                .overlay(Img(url: Api.img(card.poster, "w185")))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 6) {
                Text(card.title).font(.cairo(14, .bold)).foregroundStyle(mine ? DW.onAm : DW.tx).lineLimit(2)
                HStack(spacing: 6) {
                    NavigationLink(value: Dest.item(card.item)) {
                        Text("▶ افتحه").font(.cairo(12.5, .bold)).foregroundStyle(mine ? DW.am : DW.onAm)
                            .padding(.horizontal, 12).frame(height: 30).background(mine ? DW.onAm : DW.am, in: Capsule())
                    }.buttonStyle(.plain)
                    myListBtn
                }
            }
        }
    }
    private var myListBtn: some View {
        let on = store.isFav(card.item)
        let fg: Color = mine ? DW.onAm : DW.tx
        return Button(action: toggle) {
            Text(on ? "✓ بقائمتي" : "＋ قائمتي").font(.cairo(12.5, .bold)).foregroundStyle(fg).lineLimit(1)
                .padding(.horizontal, 10).frame(height: 30)
                .overlay(Capsule().stroke(fg.opacity(on ? 0.9 : 0.45)))
        }.buttonStyle(.plain)
    }
    private func toggle() {
        let added = store.toggle(card.item)
        toast(added ? "انضاف لقائمتي ⭐" : "انشال من قائمتي")
    }
}

/// دعوة «مشاهدة سوا»: عدّاد ١٠ دقايق من وقت الرسالة، بعدها «انتهت الدعوة»
struct FrInviteCard: View {
    let code: String
    let at: Double
    let card: FrCard?
    let mine: Bool
    let friendName: String
    let join: (String) -> Void
    private var end: Double { at + 600_000 }

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 1)) { ctx in
            inner(now: ctx.date.timeIntervalSince1970 * 1000)
        }
    }

    private func inner(now: Double) -> some View {
        let left = Int(max(0, (end - now) / 1000))
        let alive = left > 0
        let fg: Color = mine ? DW.onAm : DW.tx
        return HStack(spacing: 10) {
            if let c = card {
                Color.clear.frame(width: 46, height: 68)
                    .overlay(Img(url: Api.img(c.poster, "w185")))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                Image(systemName: "play.tv.fill").font(.system(size: 22)).foregroundStyle(fg)
                    .frame(width: 46, height: 46).background(Color(white: 1, opacity: 0.12), in: RoundedRectangle(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 4) {
                if let c = card { Text(c.title).font(.cairo(14, .bold)).foregroundStyle(fg).lineLimit(1) }
                Text("دعوة مشاهدة سوا").font(.cairo(13, .bold)).foregroundStyle(fg)
                if alive {
                    Text("يبقى " + Fr.ar(left / 60) + ":" + Fr.arStr(String(format: "%02d", left % 60)))
                        .font(.cairo(12.5)).foregroundStyle(fg.opacity(0.8))
                    if mine {
                        Text("بانتظار " + friendName + "…").font(.cairo(12.5, .semibold)).foregroundStyle(fg.opacity(0.85))
                    } else {
                        Button { join(code) } label: {
                            Text("انضمّ هسّه").font(.cairo(13, .bold)).foregroundStyle(DW.onAm)
                                .padding(.horizontal, 14).frame(height: 32).background(DW.am, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                } else {
                    Text("انتهت الدعوة").font(.cairo(12.5)).foregroundStyle(fg.opacity(0.55))
                }
            }
        }
        .opacity(alive ? 1 : 0.7)
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - القائمة المشتركة
// ═══════════════════════════════════════════════════════════════════════════
struct FrListView: View {
    let id: Int
    @Environment(\.dismiss) private var dismiss
    @State private var list: FrList? = nil
    @State private var missing = false
    @State private var askLeave = false
    @State private var editing = false
    @State private var toast: String? = nil
    private let cols = [GridItem(.adaptive(minimum: 104), spacing: 10)]

    var body: some View {
        ScrollView {
            if let l = list {
                content(l)
            } else if missing {
                VStack(spacing: 12) {
                    Text("هالقائمة مو موجودة أو طلعت منها.").font(.cairo(15)).foregroundStyle(DW.tx2)
                    NavigationLink(value: Dest.friends) { Text("أصدقائي").font(.cairo(14, .bold)).foregroundStyle(DW.am) }.buttonStyle(.plain)
                }.padding(.top, 60)
            } else {
                ProgressView().tint(DW.am).padding(.top, 80)
            }
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle(list?.name ?? "القائمة").navigationBarTitleDisplayMode(.inline)
        .frToast($toast)
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog(leaveTitle, isPresented: $askLeave, titleVisibility: .visible) {
            Button(leaveBtn, role: .destructive) { leave() }
        }
        .sheet(isPresented: $editing) {
            if let l = list {
                FrListEditSheet(list: l) { Task { await load() } }
                    .environment(\.layoutDirection, .rightToLeft)
            }
        }
    }

    private var leaveTitle: String { (list?.own ?? false) ? "تمسح القائمة للكلّ؟" : "تطلع من القائمة؟" }
    private var leaveBtn: String { (list?.own ?? false) ? "امسح القائمة" : "اطلع من القائمة" }

    private func content(_ l: FrList) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                FrAvatarStack(users: l.members)
                Text("قائمة مشتركة ويّا " + l.members.map { $0.shown }.joined(separator: "، ")).font(.cairo(13)).foregroundStyle(DW.tx2).lineLimit(2)
            }
            HStack(spacing: 8) {
                if l.own {
                    FrBtn(title: "الأعضاء والاسم") { editing = true }
                    FrBtn(title: "امسح القائمة", red: true) { askLeave = true }
                } else {
                    FrBtn(title: "اطلع من القائمة", red: true) { askLeave = true }
                }
            }
            if l.items.isEmpty {
                Text("القائمة فاضية. من صفحة أيّ فيلم اضغط «ضيفه لقائمة مشتركة».").font(.cairo(13.5)).foregroundStyle(DW.tx3).padding(.top, 20)
            } else {
                LazyVGrid(columns: cols, spacing: 14) {
                    ForEach(l.items) { x in
                        FrListGridCell(x: x) { remove(x) }
                    }
                }
            }
        }
        .padding(16)
    }

    private func load() async {
        let (s, j) = await Fr.call("list/get", ["list": id])
        if s == 200, let o = j["list"] as? J { list = Fr.list(o); missing = false }
        else if list == nil || s == 400 { missing = true; list = nil }
    }
    private func remove(_ x: FrListItem) {
        Task {
            let (s, j) = await Fr.call("list/del", ["list": id, "k": x.k])
            if s == 200, let o = j["list"] as? J { list = Fr.list(o) } else { toast = "ما صار، جرّب مرّة ثانية." }
            FrHub.shared.invalidate()
        }
    }
    private func leave() {
        Task {
            let (s, _) = await Fr.call("list/leave", ["list": id])
            FrHub.shared.invalidate()
            if s == 200 { dismiss() } else { toast = "ما صار، جرّب مرّة ثانية." }
        }
    }
}

struct FrListGridCell: View {
    let x: FrListItem
    let onRemove: () -> Void
    var body: some View {
        NavigationLink(value: Dest.item(x.card.item)) {
            PosterCard(item: x.card.item, sub: x.by.map { "ضافه " + $0.shown }, width: nil)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Image(systemName: "xmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(DW.tx)
                .frame(width: 26, height: 26).background(Color.black.opacity(0.65), in: Circle())
                .overlay(Circle().stroke(Color(white: 1, opacity: 0.2)))
                .padding(6).contentShape(Circle())
                .highPriorityGesture(TapGesture().onEnded { onRemove() })
                .accessibilityLabel("شيله من القائمة")
        }
    }
}

/// اختيار صديق (سطر بعلامة صحّ)
struct FrPickRow: View {
    let user: FrUser
    let on: Bool
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            HStack(spacing: 10) {
                FrAvatar(user: user, size: 30)
                Text(user.shown).font(.cairo(14.5, .bold)).foregroundStyle(DW.tx)
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 20)).foregroundStyle(on ? DW.am : DW.tx3)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(DW.s2, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// صاحب القائمة: الاسم والأعضاء
struct FrListEditSheet: View {
    let list: FrList
    let done: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var friends: [FrPerson] = []
    @State private var picked: Set<String> = []
    @State private var busy = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("", text: Binding(get: { name }, set: { name = String($0.prefix(50)) }), prompt: Text("اسم القائمة").foregroundColor(DW.tx3))
                        .font(.cairo(15, .bold)).foregroundStyle(DW.tx)
                        .padding(.horizontal, 14).frame(height: 46).background(DW.s2, in: RoundedRectangle(cornerRadius: 12))
                    FrHint(text: "الأعضاء")
                    ForEach(friends) { p in
                        FrPickRow(user: p.who, on: picked.contains(p.who.u)) {
                            if picked.contains(p.who.u) { picked.remove(p.who.u) } else { picked.insert(p.who.u) }
                        }
                    }
                }.padding(16)
            }
            .background(DW.bg.ignoresSafeArea())
            .navigationTitle("القائمة").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("احفظ") { save() }.disabled(busy) }
            }
        }
        .task {
            name = list.name
            picked = Set(list.members.map { $0.u })
            let (s, j) = await Fr.call("state")
            if s == 200 { friends = Fr.parseState(j).friends }
        }
    }
    private func save() {
        let was = Set(list.members.map { $0.u })
        let add: [String] = friends.map { $0.who.u }.filter { picked.contains($0) && !was.contains($0) }
        let rem: [String] = friends.map { $0.who.u }.filter { was.contains($0) && !picked.contains($0) }
        let body: J = ["list": list.id, "name": name.trimmingCharacters(in: .whitespaces), "add": add, "remove": rem]
        busy = true
        Task {
            _ = await Fr.call("list/edit", body)
            FrHub.shared.invalidate()
            busy = false
            done()
            dismiss()
        }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - صفحة العمل: أصدقاؤك + تقييمك + أرسله لصديق + ضيفه لقائمة مشتركة
// ═══════════════════════════════════════════════════════════════════════════
struct FrTitleBlock: View {
    let item: Item
    @StateObject private var acc = Account.shared
    @State private var d: FrTitle? = nil
    @State private var cur = 0
    @State private var note = ""
    @State private var spoil = false
    @State private var shown: Set<String> = []
    @State private var toast: String? = nil
    @State private var sendSheet = false
    @State private var listSheet = false

    private var card: FrCard { FrCard(kind: item.isSeries ? "series" : "movie", tid: item.id, name: item.name, poster: item.poster) }

    var body: some View {
        if acc.signedIn && Fr.validId(item.id) {
            VStack(alignment: .leading, spacing: 10) {
                if let t = d {
                    FrTitleFriends(t: t, shown: shown, reveal: { k in _ = shown.insert(k) })
                    Rectangle().fill(DW.line).frame(height: 1).padding(.vertical, 4)
                    myRating(t)
                    if t.friends > 0 {
                        HStack(spacing: 8) {
                            FrBtn(title: "أرسله لصديق") { sendSheet = true }
                            FrBtn(title: "ضيفه لقائمة مشتركة") { listSheet = true }
                        }.padding(.top, 4)
                    }
                } else {
                    ProgressView().tint(DW.am).frame(maxWidth: .infinity)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DW.s1, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(white: 1, opacity: 0.07)))
            .frToast($toast)
            .task(id: acc.token) { await load() }
            .sheet(isPresented: $sendSheet) {
                FrSendSheet(card: card) { t in toast = t }
                    .environment(\.layoutDirection, .rightToLeft)
            }
            .sheet(isPresented: $listSheet) {
                FrAddListSheet(card: card) { t in toast = t }
                    .environment(\.layoutDirection, .rightToLeft)
            }
        }
    }

    @ViewBuilder private func myRating(_ t: FrTitle) -> some View {
        Text("تقييمك").font(.cairo(15, .bold)).foregroundStyle(DW.tx2)
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { i in
                Button { pick(i) } label: {
                    Image(systemName: "star.fill").font(.system(size: 28)).foregroundStyle(i <= cur ? Color(hex: 0xF5C542) : DW.line)
                        .frame(width: 44, height: 44)
                }.buttonStyle(.plain)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        if cur > 0 {
            TextField("", text: Binding(get: { note }, set: { note = String($0.prefix(280)) }), prompt: Text("كلمة عنه لأصدقائك (اختياري)").foregroundColor(DW.tx3), axis: .vertical)
                .lineLimit(1...4).font(.cairo(14.5)).foregroundStyle(DW.tx)
                .padding(.horizontal, 14).padding(.vertical, 10).background(DW.bg, in: RoundedRectangle(cornerRadius: 12))
            Toggle(isOn: $spoil) { Text("بيه حرق").font(.cairo(14)).foregroundStyle(DW.tx2) }.tint(DW.am)
            HStack(spacing: 8) {
                FrBtn(title: "احفظ", primary: true) { save(del: false, announce: true) }
                if t.mine != nil { FrBtn(title: "امسح تقييمي") { save(del: true, announce: true) } }
            }
        }
    }

    private func load() async {
        let (s, j) = await Fr.call("title", card.json)
        guard s == 200 else { return }
        let t = Fr.parseTitle(j)
        d = t
        cur = t.mine?.r ?? 0
        note = t.mine?.note ?? ""
        spoil = t.mine?.spoil ?? false
    }
    private func pick(_ i: Int) {
        cur = i
        save(del: false, announce: false)
    }
    private func save(del: Bool, announce: Bool) {
        var b = card.json
        b["r"] = del ? 0 : cur
        b["note"] = note
        b["spoil"] = spoil ? 1 : 0
        Task {
            let (s, _) = await Fr.call("rate", b)
            if s != 200 { toast = "ما انحفظ"; return }
            if del { toast = "انمسح تقييمك"; await load() }
            else {
                if announce { toast = "انحفظ، أصدقاؤك يشوفونه" }
                if d?.mine == nil { d?.mine = FrMine(r: cur, note: note, spoil: spoil) }
            }
        }
    }
}

/// قسم «أصدقاؤك»: المعدّل + منو شافه + تقييماتهم
struct FrTitleFriends: View {
    let t: FrTitle
    let shown: Set<String>
    let reveal: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("أصدقاؤك").font(.cairo(19, .heavy)).foregroundStyle(DW.tx)
                if !t.rates.isEmpty {
                    Text("★ " + Fr.avgText(t.avg)).font(.cairo(16, .bold)).foregroundStyle(Color(hex: 0xF5C542))
                    Text("من " + Fr.ar(t.rates.count)).font(.cairo(12.5)).foregroundStyle(DW.tx3)
                }
            }
            if !t.seen.isEmpty {
                HStack(spacing: 8) {
                    FrAvatarStack(users: t.seen.map { $0.user })
                    Text(Fr.seenText(t.seen)).font(.cairo(13)).foregroundStyle(DW.tx2).lineLimit(2)
                }
            }
            ForEach(t.rates) { r in
                FrRateLine(r: r, open: shown.contains(r.id)) { reveal(r.id) }
            }
            if t.friends == 0 {
                HStack(spacing: 6) {
                    FrHint(text: "ضيف أصدقاءك حتى تشوف تقييماتهم هنا.")
                    NavigationLink(value: Dest.friends) { Text("أصدقائي").font(.cairo(12.5, .bold)).foregroundStyle(DW.am) }.buttonStyle(.plain)
                }
            } else if t.rates.isEmpty && t.seen.isEmpty {
                FrHint(text: "بعد محّد من أصدقائك قيّمه. كون إنت الأوّل.")
            }
        }
    }
}

struct FrRateLine: View {
    let r: FrRate
    let open: Bool
    let reveal: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            NavigationLink(value: Dest.frProfile(user: r.who.u)) { FrAvatar(user: r.who) }.buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    NavigationLink(value: Dest.frProfile(user: r.who.u)) {
                        Text(r.who.shown).font(.cairo(14, .bold)).foregroundStyle(DW.tx)
                    }.buttonStyle(.plain)
                    FrStars(n: r.r)
                    Text("· " + Fr.ago(r.at)).font(.cairo(11.5)).foregroundStyle(DW.tx3)
                }
                if !r.note.isEmpty {
                    if r.spoil { FrSpoiler(text: r.note, open: open, reveal: reveal) }
                    else { Text(r.note).font(.cairo(14)).foregroundStyle(DW.tx).fixedSize(horizontal: false, vertical: true) }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }
}

/// «أرسله لصديق»: اختيار صديق أو أكثر + كلمة اختياريّة ⇒ send مع بطاقة العمل
struct FrSendSheet: View {
    let card: FrCard
    let done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var friends: [FrPerson] = []
    @State private var loaded = false
    @State private var picked: Set<String> = []
    @State private var note = ""
    @State private var busy = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("أرسل «" + card.title + "»").font(.cairo(18, .heavy)).foregroundStyle(DW.tx)
                    FrHint(text: "اختار صديق أو أكثر")
                    if !loaded { ProgressView().tint(DW.am).frame(maxWidth: .infinity).padding(.top, 20) }
                    else if friends.isEmpty { Text("ضيف أصدقاء أوّل").font(.cairo(14)).foregroundStyle(DW.tx2) }
                    ForEach(friends) { p in
                        FrPickRow(user: p.who, on: picked.contains(p.who.u)) {
                            if picked.contains(p.who.u) { picked.remove(p.who.u) } else { picked.insert(p.who.u) }
                        }
                    }
                    TextField("", text: Binding(get: { note }, set: { note = String($0.prefix(300)) }), prompt: Text("كلمة ويّاه (اختياري)").foregroundColor(DW.tx3), axis: .vertical)
                        .lineLimit(1...3).font(.cairo(14.5)).foregroundStyle(DW.tx)
                        .padding(.horizontal, 14).padding(.vertical, 10).background(DW.s2, in: RoundedRectangle(cornerRadius: 12))
                        .padding(.top, 6)
                    Button(action: send) {
                        HStack(spacing: 8) {
                            if busy { ProgressView().tint(DW.onAm) }
                            Text("أرسل").font(.cairo(15, .heavy))
                        }
                        .foregroundStyle(DW.onAm).frame(maxWidth: .infinity).frame(height: 48)
                        .background(picked.isEmpty ? DW.am.opacity(0.35) : DW.am, in: Capsule())
                    }.buttonStyle(.plain).disabled(picked.isEmpty || busy).padding(.top, 6)
                }.padding(16)
            }
            .background(DW.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } } }
        }
        .task {
            let (s, j) = await Fr.call("state")
            if s == 200 { friends = Fr.parseState(j).friends }
            loaded = true
        }
    }
    private func send() {
        let to = Array(picked)
        let txt = note.trimmingCharacters(in: .whitespacesAndNewlines)
        busy = true
        Task {
            var ok = 0
            for u in to {
                let (s, _) = await Fr.call("send", ["user": u, "text": txt, "card": card.json])
                if s == 200 { ok += 1 }
            }
            busy = false
            done(ok > 0 ? "انرسل لـ" + Fr.ar(ok) + (ok == 1 ? " صديق" : " أصدقاء") : "ما انرسل، جرّب مرّة ثانية")
            dismiss()
        }
    }
}

/// «ضيفه لقائمة مشتركة»: قائمة موجودة، أو قائمة جديدة ويّا أصدقاء
struct FrAddListSheet: View {
    let card: FrCard
    let done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var lists: [FrList] = []
    @State private var friends: [FrPerson] = []
    @State private var loaded = false
    @State private var name = ""
    @State private var picked: Set<String> = []
    @State private var busy = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("ضيفه لقائمة مشتركة").font(.cairo(18, .heavy)).foregroundStyle(DW.tx)
                    if !loaded { ProgressView().tint(DW.am).frame(maxWidth: .infinity).padding(.top, 20) }
                    else if lists.isEmpty { FrHint(text: "ما عندك قوائم بعد. سوّي وحدة ويّا أصدقائك.") }
                    ForEach(lists) { l in
                        Button { add(l) } label: { FrListLine(list: l) }.buttonStyle(.plain).disabled(busy)
                    }
                    newList.padding(.top, 10)
                }.padding(16)
            }
            .background(DW.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } } }
        }
        .task {
            let (s1, j1) = await Fr.call("lists")
            if s1 == 200 { lists = Fr.lists(j1["lists"]) }
            let (s2, j2) = await Fr.call("state")
            if s2 == 200 { friends = Fr.parseState(j2).friends }
            loaded = true
        }
    }
    private var newList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("قائمة جديدة").font(.cairo(15, .bold)).foregroundStyle(DW.am)
            TextField("", text: Binding(get: { name }, set: { name = String($0.prefix(50)) }), prompt: Text("اسم القائمة، مثلًا: سهرة الجمعة").foregroundColor(DW.tx3))
                .font(.cairo(14.5)).foregroundStyle(DW.tx)
                .padding(.horizontal, 14).frame(height: 46).background(DW.s2, in: RoundedRectangle(cornerRadius: 12))
            if !friends.isEmpty { FrHint(text: "منو ويّاك؟") }
            ForEach(friends) { p in
                FrPickRow(user: p.who, on: picked.contains(p.who.u)) {
                    if picked.contains(p.who.u) { picked.remove(p.who.u) } else { picked.insert(p.who.u) }
                }
            }
            FrBtn(title: "سوّي القائمة وضيفه", primary: true) { create() }
                .disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }
    private func add(_ l: FrList) {
        var b = card.json
        b["list"] = l.id
        busy = true
        Task {
            let (s, j) = await Fr.call("list/add", b)
            busy = false
            FrHub.shared.invalidate()
            let nm = (j["list"] as? J).map { Api.str($0, "name") } ?? l.name
            done(s == 200 ? "انضاف لـ«" + nm + "»" : "ما انضاف")
            dismiss()
        }
    }
    private func create() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        let body: J = ["name": n, "members": Array(picked), "item": card.json]
        busy = true
        Task {
            let (s, j) = await Fr.call("list/new", body)
            busy = false
            FrHub.shared.invalidate()
            if s == 200 { done("سوّينا «" + n + "» وضفناه بيها") }
            else { done(Api.str(j, "error") == "too_many" ? "وصلت ٢٠ قائمة" : "ما صار") }
            dismiss()
        }
    }
}
