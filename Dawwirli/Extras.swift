import SwiftUI
import AVFoundation

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - الحساب (نفس حسابات الموقع: اسم مستخدم + كود سرّيّ يولّده السيرفر)
// ═══════════════════════════════════════════════════════════════════════════
@MainActor
final class Account: ObservableObject {
    static let shared = Account()
    @Published var user: String = UserDefaults.standard.string(forKey: "dw_acc_user") ?? ""
    @Published var token: String = UserDefaults.standard.string(forKey: "dw_acc_token") ?? ""
    @Published var lastSync: Date? = nil
    /// 1.12: نهاية اشتراك «دورلي بلس» (ثواني) — بلس يشيل الإعلانات
    @Published var plusUntil: Double = UserDefaults.standard.double(forKey: "dw_acc_plus")
    var signedIn: Bool { !token.isEmpty }
    var plusOn: Bool { signedIn && plusUntil > Date().timeIntervalSince1970 }
    private func setPlus(_ d: J) {
        let ms = ((d["plus"] as? J)?["until"] as? NSNumber)?.doubleValue ?? 0
        plusUntil = ms / 1000; UserDefaults.standard.set(plusUntil, forKey: "dw_acc_plus")
    }
    /// البثّ المباشر للمسجّلين فقط (السيرفر يطلب رمز الحساب ?t=) — nil إذا ماكو حساب
    /// 2026-11-25 مثل الموقع: الخفيف 480p (/hls480) افتراضيّ، وHD بالزرّ (dw_live_hd)
    func liveURL(_ id: String, hd: Bool? = nil) -> URL? {
        let h = hd ?? UserDefaults.standard.bool(forKey: "dw_live_hd")
        return signedIn ? URL(string: Cfg.base + (h ? "/hls" : "/hls480") + "?stream_id=" + Api.enc(id) + "&t=" + Api.enc(token)) : nil
    }

    private func set(_ u: String, _ t: String) {
        user = u; token = t
        UserDefaults.standard.set(u, forKey: "dw_acc_user"); UserDefaults.standard.set(t, forKey: "dw_acc_token")
    }

    static func errText(_ code: String) -> String {
        switch code {
        case "short_name": return "الاسم قصير — ٣ أحرف على الأقلّ."
        case "taken": return "هذا الاسم محجوز، جرّب غيره."
        case "device_limit": return "وصلت الحدّ الأعلى للحسابات من هذا الجهاز."
        case "bad_login": return "الاسم أو كلمة المرور غلط."
        case "too_many": return "محاولات هواية — انتظر شوي وجرّب."
        case "banned": return "هذا الحساب موقوف."
        case "bad_email": return "الإيميل مو صحيح، تأكّد منه."
        case "email_taken": return "هذا الإيميل مسجّل بحساب ثاني. ادخل بيه أو استعمل «نسيت كلمة المرور»."
        case "weak_pw": return "كلمة المرور قصيرة أو مشهورة كلّش — ٦ حروف أو أرقام على الأقلّ."
        case "bad_code": return "الرمز غلط، تأكّد منه."
        case "expired": return "الرمز انتهى، اطلب رمز جديد."
        case "no_email": return "ماكو حساب بهذا الإيميل."
        case "wait": return "انتظر دقيقة قبل ما تطلب رمز جديد."
        case "mail_off", "mail_fail": return "ما كدرنا نبعث الإيميل هسّه، جرّب بعد شوي."
        default: return "تعذّر الاتّصال بالسيرفر — جرّب مرّة ثانية."
        }
    }

    /// POST يرجّع رمز الحالة والجسم (حتى لو خطأ) — نحتاج رمز الخطأ من السيرفر
    private func call(_ path: String, _ body: J) async -> (Int, J) {
        guard let u = URL(string: Cfg.base + path), let data = try? JSONSerialization.data(withJSONObject: body) else { return (0, [:]) }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = data
        guard let res = try? await Api.session.data(for: r), let h = res.1 as? HTTPURLResponse else { return (0, [:]) }
        let j = ((try? JSONSerialization.jsonObject(with: res.0)) as? J) ?? [:]
        return (h.statusCode, j)
    }

    // ── صيغة الموقع: favs = {id: {id,name,poster,kind,ext,rating,at}} · resume = {"movie:ID": {t,d,at,name,poster,kind,id,ext}}
    private func favsMap() -> J {
        var m = J(); let now = Date().timeIntervalSince1970 * 1000
        for it in Store.shared.fav {
            let o: J = ["id": it.id, "name": it.name, "poster": it.poster, "kind": it.kind, "ext": it.ext, "rating": it.rating, "at": now]
            m[it.id] = o
        }
        return m
    }
    private func resumeMap() -> J {
        var m = J()
        for r in Store.shared.resume.values where r.kind == "movie" {
            let o: J = ["t": r.t, "d": r.d, "at": r.at * 1000, "name": r.card.name, "poster": r.card.poster, "kind": "movie", "id": r.id, "ext": r.ext, "episodes": NSNull(), "epIndex": -1]
            m["movie:" + r.id] = o
        }
        return m
    }
    private func apply(_ d: J) {
        setPlus(d)
        if let f = d["favs"] as? J {
            let items = f.values.compactMap { $0 as? J }.filter { let k = Api.str($0, "kind"); return k == "movie" || k == "series" }.map(Api.item)
            Store.shared.mergeFavs(items)
        }
        if let r = d["resume"] as? J {
            var recs = [ResumeRec]()
            for (k, v) in r {
                guard k.hasPrefix("movie:"), let o = v as? J, Api.str(o, "kind") == "movie" else { continue }
                let t = (o["t"] as? NSNumber)?.doubleValue ?? 0, dur = (o["d"] as? NSNumber)?.doubleValue ?? 0, at = ((o["at"] as? NSNumber)?.doubleValue ?? 0) / 1000
                let id = Api.str(o, "id"); if id.isEmpty || dur <= 0 { continue }
                let ext = Api.str(o, "ext").isEmpty ? "mp4" : Api.str(o, "ext")
                recs.append(ResumeRec(kind: "movie", id: id, ext: ext, t: t, d: dur, at: at,
                                      card: Item(id: id, kind: "movie", name: Api.str(o, "name"), poster: Api.str(o, "poster"), ext: ext)))
            }
            Store.shared.mergeResume(recs)
        }
    }

    // 1.12 (2026-12-07): التسجيل القديم (اسم + كود) انسدّ بالسيرفر ⇒ مثل الموقع: إيميل + كلمة مرور + رمز للإيميل
    private func base() -> J { ["device": Api.dev, "brand": "dw"] }
    private func done(_ st: Int, _ d: J) async -> String? {
        guard st == 200, !Api.str(d, "token").isEmpty else { return Account.errText(Api.str(d, "error")) }
        set(Api.str(d, "user"), Api.str(d, "token")); apply(d); lastSync = Date()
        await sync()      // يرفع قائمة الجهاز للحساب
        return nil
    }
    /// دخول بالاسم أو الإيميل + كلمة المرور (الحسابات القديمة تدخل بكودها بخانة كلمة المرور)
    func pwLogin(_ who: String, _ pw: String) async -> String? {
        var b = base(); b["user"] = who; b["password"] = pw
        let (st, d) = await call("/api/acc/pw/login", b); return await done(st, d)
    }
    /// يبعث رمز ٦ أرقام للإيميل — purpose: signup | login | reset
    func sendCode(_ purpose: String, email: String, user: String = "", pw: String = "") async -> String? {
        var b = base(); b["purpose"] = purpose; b["email"] = email
        if purpose == "signup" { b["user"] = user; b["password"] = pw }
        let (st, d) = await call("/api/acc/email/send", b)
        return st == 200 && (d["ok"] as? Bool) == true ? nil : Account.errText(Api.str(d, "error"))
    }
    /// يرجّع (خطأ، أيّام الهديّة)
    func signup(email: String, user: String, pw: String, code: String) async -> (String?, Int) {
        var b = base(); b["email"] = email; b["user"] = user; b["password"] = pw; b["ecode"] = code
        let (st, d) = await call("/api/acc/email/signup", b)
        let trial = (d["trial"] as? NSNumber)?.intValue ?? 0
        return (await done(st, d), trial)
    }
    func codeLogin(email: String, code: String) async -> String? {
        var b = base(); b["email"] = email; b["ecode"] = code
        let (st, d) = await call("/api/acc/email/login", b); return await done(st, d)
    }
    func reset(email: String, pw: String, code: String) async -> String? {
        var b = base(); b["email"] = email; b["password"] = pw; b["ecode"] = code
        let (st, d) = await call("/api/acc/pw/reset", b); return await done(st, d)
    }
    func logout() async {
        let t = token; set("", ""); plusUntil = 0; UserDefaults.standard.set(0.0, forKey: "dw_acc_plus")
        _ = await call("/api/acc/logout", ["token": t])
    }
    /// مزامنة القائمة ومواضع الأفلام مع الحساب (الأحدث يفوز) — الجلسة المنتهية تطلّعك
    func sync() async {
        guard signedIn else { return }
        let (st, d) = await call("/api/acc/sync", ["token": token, "favs": favsMap(), "resume": resumeMap()])
        guard st == 200 else { return }
        if (d["ok"] as? Bool) == true { apply(d); lastSync = Date() } else { set("", "") }
    }
}

struct AccountView: View {
    @StateObject private var acc = Account.shared
    @EnvironmentObject var store: Store
    @State private var mode = 0          // 0 دخول · 1 حساب جديد · 2 دخول برمز · 3 نسيت كلمة المرور
    @State private var step = 0          // 0 الخانات · 1 كتابة الرمز
    @State private var name = ""
    @State private var email = ""
    @State private var pw = ""
    @State private var code = ""
    @State private var err = ""
    @State private var busy = false
    @State private var gift = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if gift > 0 && acc.signedIn {
                    Text("🎁 انضافلك \(gift) أيّام دورلي بلس بلا إعلانات").font(.cairo(15, .heavy)).foregroundStyle(DW.tx)
                        .padding(14).frame(maxWidth: .infinity).background(DW.am.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
                }
                if acc.signedIn { signedIn } else { form }
            }.padding(16)
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("حسابي").navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
    }

    private var signedIn: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Image(systemName: "person.crop.circle.badge.checkmark").font(.system(size: 44)).foregroundStyle(DW.green)
                Text(acc.user).font(.cairo(22, .heavy)).foregroundStyle(DW.tx)
                Text("قائمتك ومواضع أفلامك تنحفظ بحسابك وتنتقل بين أجهزتك والموقع").font(.cairo(12.5)).foregroundStyle(DW.tx3).multilineTextAlignment(.center)
            }.padding(.top, 8)
            Text(acc.plusOn ? "⭐ دورلي بلس مفعّل — بلا إعلانات لحدّ " + Date(timeIntervalSince1970: acc.plusUntil).formatted(date: .numeric, time: .omitted) : "دورلي بلس غير مفعّل — بلس يشيل الإعلانات")
                .font(.cairo(13, .bold)).foregroundStyle(acc.plusOn ? DW.green : DW.tx3).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                box("\(store.fav.count)", "بقائمتي"); box("\(store.resume.count)", "شاهدتها")
            }
            Button {
                busy = true; Task { await acc.sync(); busy = false }
            } label: {
                HStack(spacing: 8) { if busy { ProgressView().tint(DW.onAm) } else { Image(systemName: "arrow.triangle.2.circlepath") }; Text("مزامنة الآن").font(.cairo(15, .heavy)) }
                    .foregroundStyle(DW.onAm).frame(maxWidth: .infinity).frame(height: 50).background(DW.am, in: Capsule())
            }.buttonStyle(.plain).disabled(busy)
            if let s = acc.lastSync { Text("آخر مزامنة: " + s.formatted(date: .omitted, time: .shortened)).font(.cairo(11.5)).foregroundStyle(DW.tx3) }
            Button(role: .destructive) { Task { await acc.logout() } } label: {
                Text("تسجيل الخروج").font(.cairo(14, .bold)).foregroundStyle(DW.red).frame(maxWidth: .infinity).frame(height: 46).overlay(Capsule().stroke(DW.red.opacity(0.5)))
            }.buttonStyle(.plain)
        }
    }

    private var canGo: Bool {
        let n = name.trimmingCharacters(in: .whitespaces), e = email.trimmingCharacters(in: .whitespaces)
        if busy { return false }
        switch (mode, step) {
        case (0, _): return n.count >= 3 && !pw.isEmpty
        case (1, 0): return n.count >= 3 && e.contains("@") && pw.count >= 6
        case (_, 0): return e.count >= 3
        case (3, _): return code.count == 6 && pw.count >= 6
        default: return code.count == 6
        }
    }
    private func go(_ m: Int) { mode = m; step = 0; err = ""; code = "" }

    private var form: some View {
        VStack(spacing: 14) {
            if mode <= 1 {
                Picker("", selection: Binding(get: { mode }, set: { go($0) })) { Text("تسجيل دخول").tag(0); Text("حساب جديد").tag(1) }.pickerStyle(.segmented)
                Text(mode == 0 ? "ادخل باسمك أو إيميلك وكلمة المرور — نفس حسابك بالموقع." : "سوّي حساب بالإيميل وخذ ٧ أيّام دورلي بلس هديّة بلا إعلانات.")
                    .font(.cairo(13)).foregroundStyle(DW.tx2).multilineTextAlignment(.center)
            } else {
                Text(mode == 2 ? "ادخل برمز للإيميل" : "نسيت كلمة المرور").font(.cairo(17, .heavy)).foregroundStyle(DW.tx)
            }
            if mode == 0 {
                field("الاسم أو الإيميل", text: $name, mono: false, kb: .emailAddress)
                secure("كلمة المرور", $pw)
            } else if step == 0 {
                if mode == 1 { field("اسمك (يطلع للناس)", text: $name, mono: false) }
                field(mode == 2 ? "الإيميل أو الاسم" : "الإيميل", text: $email, mono: false, kb: .emailAddress)
                if mode == 1 { secure("كلمة المرور (٦ على الأقلّ)", $pw) }
            } else {
                Text("بعثنا رمز من ٦ أرقام لإيميلك. إذا ما لكيته شوف البريد غير المرغوب (Spam).").font(.cairo(13)).foregroundStyle(DW.tx2).multilineTextAlignment(.center)
                field("الرمز", text: Binding(get: { code }, set: { code = String($0.filter(\.isNumber).prefix(6)) }), mono: true, kb: .numberPad)
                if mode == 3 { secure("كلمة المرور الجديدة", $pw) }
            }
            if !err.isEmpty { Text(err).font(.cairo(13, .bold)).foregroundStyle(DW.red).multilineTextAlignment(.center) }
            Button {
                err = ""; busy = true
                let n = name.trimmingCharacters(in: .whitespaces), e = email.trimmingCharacters(in: .whitespaces)
                Task {
                    if mode == 0 { if let x = await acc.pwLogin(n, pw) { err = x } }
                    else if step == 0 {
                        if let x = await acc.sendCode(mode == 1 ? "signup" : mode == 2 ? "login" : "reset", email: e, user: n, pw: pw) { err = x } else { step = 1 }
                    } else if mode == 1 { let r = await acc.signup(email: e, user: n, pw: pw, code: code); if let x = r.0 { err = x } else { gift = r.1 } }
                    else if mode == 2 { if let x = await acc.codeLogin(email: e, code: code) { err = x } }
                    else { if let x = await acc.reset(email: e, pw: pw, code: code) { err = x } }
                    busy = false
                }
            } label: {
                HStack(spacing: 8) { if busy { ProgressView().tint(DW.onAm) }
                    Text(mode == 0 ? "دخول" : step == 0 ? "ابعث الرمز" : mode == 1 ? "سوّي الحساب" : mode == 3 ? "غيّر كلمة المرور وادخل" : "دخول").font(.cairo(15.5, .heavy)) }
                    .foregroundStyle(DW.onAm).frame(maxWidth: .infinity).frame(height: 50).background(DW.am, in: Capsule())
            }.buttonStyle(.plain).disabled(!canGo)
            HStack {
                if mode == 0 {
                    link("نسيت كلمة المرور؟") { email = name.contains("@") ? name : ""; go(3) }
                    Spacer()
                    link("ادخل برمز للإيميل") { email = name; go(2) }
                } else if mode >= 2 { link("رجوع") { go(0) } }
                else if step == 1 { link("غيّر الإيميل") { step = 0; code = "" } }
            }
            Text("الحساب اختياريّ — التطبيق يشتغل كامل بدونه.").font(.cairo(11.5)).foregroundStyle(DW.tx3)
        }
    }
    private func link(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Text(t).font(.cairo(13)).underline().foregroundStyle(DW.tx2) }.buttonStyle(.plain).disabled(busy)
    }
    private func secure(_ ph: String, _ text: Binding<String>) -> some View {
        SecureField("", text: text, prompt: Text(ph).foregroundColor(DW.tx3))
            .font(.cairo(16, .bold)).foregroundStyle(DW.tx).multilineTextAlignment(.center)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .padding(.vertical, 13).padding(.horizontal, 14).background(DW.s2, in: RoundedRectangle(cornerRadius: 14))
    }

    private func field(_ ph: String, text: Binding<String>, mono: Bool, kb: UIKeyboardType = .default) -> some View {
        TextField("", text: text, prompt: Text(ph).foregroundColor(DW.tx3))
            .keyboardType(kb)
            .font(mono ? .system(size: 17, weight: .bold, design: .monospaced) : .cairo(16, .bold))
            .foregroundStyle(DW.tx).multilineTextAlignment(.center)
            .textInputAutocapitalization(mono ? .characters : .never).autocorrectionDisabled()
            .padding(.vertical, 13).padding(.horizontal, 14).background(DW.s2, in: RoundedRectangle(cornerRadius: 14))
    }
    private func box(_ v: String, _ l: String) -> some View {
        VStack(spacing: 1) { Text(v).font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundStyle(DW.tx); Text(l).font(.cairo(11)).foregroundStyle(DW.tx3) }
            .frame(maxWidth: .infinity).padding(.vertical, 10).background(DW.s1, in: RoundedRectangle(cornerRadius: 14))
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - الإعلانات المنبثقة + إعلان الموقع + تنبيه التحديث (نفس اللي يطلع بالموقع)
// ═══════════════════════════════════════════════════════════════════════════
struct PopAd: Identifiable, Equatable {
    var id: String; var title: String; var text: String; var badge: String; var poster: String; var backdrop: String
    var btn: String; var url: String; var target: Item?; var dur: Double
}
struct UpdateInfo: Equatable { var version: String; var notes: String; var url: String }
struct Announce: Equatable { var id: String; var text: String }

@MainActor
final class Notices: ObservableObject {
    static let shared = Notices()
    @Published var pop: PopAd? = nil
    @Published var update: UpdateInfo? = nil
    @Published var announce: Announce? = nil
    private let ud = UserDefaults.standard

    func check() async {
        // ١) تحديث التطبيق
        if let d = try? await Api.obj("/app-version.json", fresh: true), let ios = d["ios"] as? J {
            let remote = Int(Api.str(ios, "build")) ?? 0
            let mine = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0") ?? 0
            let day = Int(Date().timeIntervalSince1970 / 86400)
            if remote > mine, ud.integer(forKey: "dw_upd_snooze") != day {
                let u = Api.str(ios, "url")
                update = UpdateInfo(version: Api.str(ios, "version"), notes: Api.str(ios, "notes"), url: u.hasPrefix("http") ? u : Cfg.base + u)
            }
        }
        // ٢) إعلان الموقع (شريط)
        if let d = try? await Api.obj("/api/announce", fresh: true), (d["active"] as? Bool) == true {
            let id = Api.str(d, "id"), text = Api.str(d, "text")
            if !text.isEmpty, ud.string(forKey: "dw_ann_seen") != id { announce = Announce(id: id, text: text) }
        }
        // ٣) الإعلان المنبثق: أوّل إعلان مستحقّ (نفس قاعدة الموقع: gapDays=0 ⇒ مرّة وحدة لكلّ جهاز)
        guard update == nil, let d = try? await Api.obj("/api/popad", fresh: true) else { return }
        let now = Date().timeIntervalSince1970
        for o in (d["items"] as? [J]) ?? [] {
            let id = Api.str(o, "id"); if id.isEmpty { continue }
            let last = ud.double(forKey: "dw_pop_" + id)
            let gap = (o["gapDays"] as? NSNumber)?.doubleValue ?? 0
            if last > 0 && (gap <= 0 || now - last < gap * 86400) { continue }
            var target: Item? = nil
            if let t = o["target"] as? J, !Api.str(t, "id").isEmpty { target = Api.item(t) }
            ud.set(now, forKey: "dw_pop_" + id)
            pop = PopAd(id: id, title: Api.str(o, "title"), text: Api.str(o, "text"), badge: Api.str(o, "badge"), poster: Api.str(o, "poster"),
                        backdrop: Api.str(o, "backdrop"), btn: Api.str(o, "btn"), url: Api.str(o, "url"), target: target,
                        dur: max(5, (o["dur"] as? NSNumber)?.doubleValue ?? 10))
            event(id, "view")
            break
        }
    }
    func event(_ id: String, _ ev: String) { Task { _ = try? await Api.post("/api/popad/ev", ["id": id, "ev": ev]) } }
    func closePop(_ ev: String) { if let p = pop { event(p.id, ev) }; withAnimation(.easeOut(duration: 0.25)) { pop = nil } }
    func snoozeUpdate() { ud.set(Int(Date().timeIntervalSince1970 / 86400), forKey: "dw_upd_snooze"); withAnimation { update = nil } }
    func dismissAnnounce() { if let a = announce { ud.set(a.id, forKey: "dw_ann_seen") }; withAnimation { announce = nil } }
}

struct NoticeOverlay: View {
    @StateObject private var n = Notices.shared
    var open: (Item) -> Void
    @Environment(\.openURL) private var openURL
    @State private var left = 1.0

    var body: some View {
        ZStack(alignment: .top) {
            if let a = n.announce {
                HStack(spacing: 10) {
                    Image(systemName: "megaphone.fill").foregroundStyle(DW.am)
                    Text(a.text).font(.cairo(13, .bold)).foregroundStyle(DW.tx).lineLimit(3)
                    Spacer(minLength: 0)
                    Button { n.dismissAnnounce() } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(DW.tx2).frame(width: 30, height: 30) }
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(DW.am.opacity(0.4)))
                .padding(.horizontal, 12).padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            if let u = n.update { card(update: u) }
            else if let p = n.pop { card(pop: p) }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: n.pop)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: n.update)
    }

    private func shell<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            VStack(spacing: 0) { c() }
                .frame(maxWidth: 340)
                .background(DW.s1, in: RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color(white: 1, opacity: 0.12)))
                .shadow(color: .black.opacity(0.6), radius: 30, y: 12)
                .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity.combined(with: .scale(scale: 0.94)))
    }

    private func card(update u: UpdateInfo) -> some View {
        shell {
            VStack(spacing: 12) {
                Image(systemName: "arrow.down.app.fill").font(.system(size: 40)).foregroundStyle(DW.am).padding(.top, 22)
                Text("تحديث جديد لدورلي" + (u.version.isEmpty ? "" : "  \(u.version)")).font(.cairo(18, .heavy)).foregroundStyle(DW.tx)
                if !u.notes.isEmpty { Text(u.notes).font(.cairo(13.5)).foregroundStyle(DW.tx2).multilineTextAlignment(.center).padding(.horizontal, 18) }
                Button { if let x = URL(string: u.url) { openURL(x) }; n.snoozeUpdate() } label: {
                    Text("نزّل التحديث").font(.cairo(15.5, .heavy)).foregroundStyle(DW.onAm).frame(maxWidth: .infinity).frame(height: 48).background(DW.am, in: Capsule())
                }.buttonStyle(.plain).padding(.horizontal, 18)
                Button { n.snoozeUpdate() } label: { Text("بعدين").font(.cairo(13.5, .bold)).foregroundStyle(DW.tx3) }.padding(.bottom, 16)
            }
        }
    }

    private func card(pop p: PopAd) -> some View {
        shell {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 0) {
                    let art = p.backdrop.isEmpty ? p.poster : p.backdrop
                    if !art.isEmpty {
                        Color.clear.frame(height: p.backdrop.isEmpty ? 250 : 170)
                            .overlay(Img(url: Api.img(art, "w500"), mode: p.backdrop.isEmpty && p.poster.hasPrefix("/") ? .fit : .fill)).clipped()
                            .overlay(LinearGradient(colors: [Color.clear, DW.s1], startPoint: .center, endPoint: .bottom))
                    }
                    VStack(spacing: 10) {
                        if !p.badge.isEmpty {
                            Text(p.badge).font(.cairo(11.5, .bold)).foregroundStyle(DW.am).padding(.horizontal, 10).padding(.vertical, 3)
                                .background(DW.am.opacity(0.14), in: Capsule()).overlay(Capsule().stroke(DW.am.opacity(0.4)))
                        }
                        if !p.title.isEmpty { Text(Api.clean(p.title).isEmpty ? p.title : Api.clean(p.title)).font(.cairo(19, .heavy)).foregroundStyle(DW.tx).multilineTextAlignment(.center) }
                        if !p.text.isEmpty { Text(p.text).font(.cairo(13.5)).foregroundStyle(DW.tx2).multilineTextAlignment(.center).lineSpacing(3) }
                        if p.target != nil || !p.url.isEmpty {
                            Button {
                                let t = p.target, u = p.url
                                n.closePop("click")
                                if let t { open(t) } else if let x = URL(string: u.hasPrefix("http") ? u : Cfg.base + u) { openURL(x) }
                            } label: {
                                Text(p.btn.isEmpty ? "شاهد الآن" : p.btn).font(.cairo(15.5, .heavy)).foregroundStyle(DW.onAm)
                                    .frame(maxWidth: .infinity).frame(height: 48).background(DW.am, in: Capsule())
                            }.buttonStyle(.plain)
                        }
                        // شريط العدّ: يسدّ الإعلان لحاله لمّا يخلص
                        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Color(white: 1, opacity: 0.12)); Capsule().fill(DW.am).frame(width: g.size.width * left) } }
                            .frame(height: 3).environment(\.layoutDirection, .leftToRight)
                    }.padding(.horizontal, 18).padding(.top, art.isEmpty ? 22 : 4).padding(.bottom, 16)
                }
                .clipShape(RoundedRectangle(cornerRadius: 24))
                Button { n.closePop("close") } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(DW.tx)
                        .frame(width: 34, height: 34).background(Color.black.opacity(0.55), in: Circle())
                }.padding(10)
            }
        }
        .onAppear {
            left = 1
            withAnimation(.linear(duration: p.dur)) { left = 0 }
            let id = p.id
            DispatchQueue.main.asyncAfter(deadline: .now() + p.dur) { if n.pop?.id == id { n.closePop("close") } }
        }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - التنزيلات (مشاهدة بلا نت)
// ═══════════════════════════════════════════════════════════════════════════
struct DLRec: Codable, Identifiable, Hashable {
    var key: String; var kind: String; var mid: String; var ext: String; var title: String; var label: String
    var card: Item; var size: Int64; var at: Double
    var season: Int? = nil; var episode: Int? = nil
    var id: String { key }
}

final class DL: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = DL()
    @Published var done: [DLRec] = []
    @Published var progress: [String: Double] = [:]
    private var pending: [String: DLRec] = [:]
    private let ud = UserDefaults.standard
    private var session: URLSession!

    static let dir: URL = {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("dl", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    static func key(_ kind: String, _ id: String, _ ext: String) -> String { "\(kind)_\(id)_\(ext.lowercased())" }
    static func file(_ key: String) -> URL { dir.appendingPathComponent(key + ".mp4") }
    static func sub(_ key: String) -> URL { dir.appendingPathComponent(key + ".vtt") }

    override init() {
        super.init()
        if let x = ud.data(forKey: "dw_dl"), let v = try? JSONDecoder().decode([DLRec].self, from: x) {
            done = v.filter { FileManager.default.fileExists(atPath: DL.file($0.key).path) }
        }
        if let x = ud.data(forKey: "dw_dl_pending"), let v = try? JSONDecoder().decode([String: DLRec].self, from: x) { pending = v }
        // جلسة خلفيّة: التنزيل يكمّل حتى لو طلعت من التطبيق
        let c = URLSessionConfiguration.background(withIdentifier: "watch.dawwirli.app.dl")
        c.isDiscretionary = false; c.sessionSendsLaunchEvents = false
        c.httpAdditionalHeaders = ["User-Agent": "Dawwirli-iOS/1.6"]
        session = URLSession(configuration: c, delegate: self, delegateQueue: nil)
        session.getTasksWithCompletionHandler { [weak self] _, _, dls in
            let live = Set(dls.compactMap { $0.taskDescription })
            DispatchQueue.main.async {
                guard let self else { return }
                for k in live { if self.progress[k] == nil { self.progress[k] = 0 } }
                // تنزيلات معلّقة بلا مهمّة حيّة (التطبيق انسدّ قسرًا) ⇒ ننظّفها
                let dead = self.pending.keys.filter { !live.contains($0) }
                for k in dead { self.pending.removeValue(forKey: k) }
                self.savePending()
            }
        }
    }

    private func saveDone() { if let x = try? JSONEncoder().encode(done) { ud.set(x, forKey: "dw_dl") } }
    private func savePending() { if let x = try? JSONEncoder().encode(pending) { ud.set(x, forKey: "dw_dl_pending") } }
    func has(_ key: String) -> Bool { done.contains { $0.key == key } }
    func rec(_ key: String) -> DLRec? { done.first { $0.key == key } }
    var totalBytes: Int64 { done.reduce(0) { $0 + $1.size } }

    /// يبدأ التنزيل — يرجّع نصّ الخطأ إذا ما گدر (nil = بدأ)
    @MainActor
    func start(_ m: Media) async -> String? {
        let key = DL.key(m.kind, m.id, m.ext)
        if progress[key] != nil || has(key) { return nil }
        guard let u = URL(string: Cfg.base + "/download/" + Api.enc(key) + "?name=" + Api.enc(m.title)) else { return "رابط غلط" }
        // السيرفر ينزّل بس الأعمال اللي عنده نسخة جاهزة على قرصه (حتى ما يمسك خطّ المزوّد) — نسأله أوّل
        var rq = URLRequest(url: u); rq.setValue("bytes=0-1", forHTTPHeaderField: "Range"); rq.timeoutInterval = 12
        let code = ((try? await Api.session.data(for: rq))?.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 || code == 206 else {
            return code == 404 ? "هذا العمل ما عندنا نسخة منه جاهزة للتنزيل بعد.\nالتنزيل يشتغل للأعمال المحفوظة على سيرفرنا — والباقي تشوفه أونلاين." : "تعذّر التنزيل هسه — جرّب بعد شوي"
        }
        pending[key] = DLRec(key: key, kind: m.kind, mid: m.id, ext: m.ext, title: m.title, label: m.label, card: m.card, size: 0,
                             at: Date().timeIntervalSince1970, season: m.season, episode: m.episode)
        savePending(); progress[key] = 0
        let t = session.downloadTask(with: u); t.taskDescription = key; t.resume()
        // الترجمة العربيّة تنحفظ ويّا الفيلم
        Task {
            let r = await Api.subtitles(kind: m.kind, id: m.id, title: m.title, season: m.season, episode: m.episode)
            if let f = r.tracks.first, let su = URL(string: f.url), let d = try? await Api.session.data(from: su) { try? d.0.write(to: DL.sub(key)) }
        }
        return nil
    }

    @MainActor
    func cancel(_ key: String) {
        session.getTasksWithCompletionHandler { _, _, dls in dls.filter { $0.taskDescription == key }.forEach { $0.cancel() } }
        progress.removeValue(forKey: key); pending.removeValue(forKey: key); savePending()
    }
    @MainActor
    func remove(_ key: String) {
        try? FileManager.default.removeItem(at: DL.file(key)); try? FileManager.default.removeItem(at: DL.sub(key))
        done.removeAll { $0.key == key }; saveDone()
    }

    private func finish(_ key: String, ok: Bool, size: Int64) {
        progress.removeValue(forKey: key)
        if ok, var r = pending[key] { r.size = size; r.at = Date().timeIntervalSince1970; done.removeAll { $0.key == key }; done.insert(r, at: 0); saveDone() }
        pending.removeValue(forKey: key); savePending()
    }

    // ── URLSessionDownloadDelegate (تُنادى من خيط الخلفيّة)
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let k = downloadTask.taskDescription, totalBytesExpectedToWrite > 0 else { return }
        let p = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        DispatchQueue.main.async { if self.progress[k] != nil { self.progress[k] = p } }
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let k = downloadTask.taskDescription else { return }
        let code = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        let dst = DL.file(k)
        var size: Int64 = 0
        if code == 200 || code == 206 {
            try? FileManager.default.removeItem(at: dst)
            if (try? FileManager.default.moveItem(at: location, to: dst)) != nil {
                size = ((try? FileManager.default.attributesOfItem(atPath: dst.path))?[.size] as? NSNumber)?.int64Value ?? 0
            }
        }
        DispatchQueue.main.async { self.finish(k, ok: size > 200_000, size: size) }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let k = task.taskDescription, error != nil else { return }
        DispatchQueue.main.async { self.finish(k, ok: false, size: 0) }
    }
}

/// زرّ التنزيل: تنزيل ← نسبة ← منزَّل (ضغطة على «منزَّل» تشغّل النسخة بلا نت)
struct DLButton: View {
    let media: Media
    var compact = false
    @ObservedObject private var dl = DL.shared
    @State private var err = ""
    @State private var asking = false
    private var key: String { DL.key(media.kind, media.id, media.ext) }

    private func tap(_ have: Bool, _ running: Bool) {
        if have { if let r = dl.rec(key) { Player.offline(r) } }
        else if running { dl.cancel(key) }
        else if !asking { asking = true; Task { if let e = await dl.start(media) { err = e }; asking = false } }
    }

    var body: some View {
        let p = dl.progress[key], have = dl.has(key)
        let tint = have ? DW.green : DW.am
        Button { tap(have, p != nil) } label: {
            if compact {
                HStack(spacing: 5) {
                    if asking { ProgressView().controlSize(.small).tint(DW.am) }
                    else { Image(systemName: have ? "checkmark.circle.fill" : (p != nil ? "xmark" : "arrow.down.to.line")).font(.system(size: 12, weight: .bold)) }
                    Text(have ? "منزَّلة" : (p.map { "\(Int($0 * 100))٪" } ?? "تنزيل")).font(.cairo(11.5, .bold)).lineLimit(1)
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 10).frame(height: 30)
                .background(tint.opacity(0.13), in: Capsule())
                .overlay(Capsule().stroke(tint.opacity(0.35)))
                .contentShape(Rectangle())
            } else {
                HStack(spacing: 12) {
                    ZStack {
                        if asking { ProgressView().tint(DW.am) }
                        else { Image(systemName: have ? "checkmark" : (p != nil ? "xmark" : "arrow.down.to.line")).font(.system(size: 16, weight: .bold)).foregroundStyle(tint) }
                    }
                    .frame(width: 38, height: 38).background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 11))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(have ? "منزَّل على جهازك" : (p != nil ? "جارِ التنزيل…" : "تنزيل")).font(.cairo(14.5, .heavy)).foregroundStyle(DW.tx)
                        Text(have ? "اضغط وشوفه بلا نت" : (p != nil ? "اضغط للإلغاء — يكمّل حتى لو طلعت من التطبيق" : "احفظه وشوفه بلا نت")).font(.cairo(11.5)).foregroundStyle(DW.tx3).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if let p { Text("\(Int(p * 100))٪").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(DW.am) }
                }
                .padding(.horizontal, 12).frame(height: 58).frame(maxWidth: .infinity)
                .background(DW.s1, in: RoundedRectangle(cornerRadius: 16))
                .overlay(alignment: .bottomLeading) {
                    if let p { GeometryReader { g in Rectangle().fill(DW.am).frame(width: g.size.width * max(0.02, p)) }.frame(height: 3).environment(\.layoutDirection, .leftToRight) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(tint.opacity(0.35)))
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .alert("التنزيل", isPresented: Binding(get: { !err.isEmpty }, set: { if !$0 { err = "" } })) {
            Button("تمام", role: .cancel) {}
        } message: { Text(err) }
    }
}

/// «تنزيل الموسم كامل» — يبدّي كلّ حلقات الموسم اللي ما منزَّلة
struct SeasonDL: View {
    let show: Item; let eps: [Ep]
    @ObservedObject private var dl = DL.shared
    @State private var busy = false
    @State private var msg = ""
    private var left: [Ep] {
        eps.filter { let k = DL.key("series", $0.id, $0.ext); return !dl.has(k) && dl.progress[k] == nil }
    }
    var body: some View {
        Group {
            if !left.isEmpty {
                Button { run(left) } label: {
                    HStack(spacing: 8) {
                        if busy { ProgressView().controlSize(.small).tint(DW.am) } else { Image(systemName: "square.and.arrow.down.on.square").font(.system(size: 14, weight: .bold)) }
                        Text("تنزيل الموسم كامل (\(left.count) حلقة)").font(.cairo(13.5, .bold))
                    }
                    .foregroundStyle(DW.am).frame(maxWidth: .infinity).frame(height: 44)
                    .background(DW.am.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(DW.am.opacity(0.3)))
                }.buttonStyle(.plain).disabled(busy)
            }
        }
        .alert("التنزيل", isPresented: Binding(get: { !msg.isEmpty }, set: { if !$0 { msg = "" } })) {
            Button("تمام", role: .cancel) {}
        } message: { Text(msg) }
    }
    private func run(_ list: [Ep]) {
        busy = true
        Task { @MainActor in
            var ok = 0
            for e in list {
                let m = Media(kind: "series", id: e.id, ext: e.ext, title: show.title, card: show, label: "م\(e.season) ح\(e.num)", season: e.season, episode: e.num)
                if await dl.start(m) == nil { ok += 1 } else if ok == 0 { break }     // أوّل حلقة مو مجهّزة ⇒ الموسم كلّه مو مجهّز
            }
            busy = false
            msg = ok > 0 ? "بدأ تنزيل \(ok) حلقة — تلگاها بـ«تنزيلاتي»."
                         : "هذا المسلسل ما عندنا نسخة منه جاهزة للتنزيل بعد.\nالتنزيل يشتغل للأعمال المحفوظة على سيرفرنا — والباقي تشوفه أونلاين."
        }
    }
}

struct DownloadsView: View {
    @StateObject private var dl = DL.shared
    private func mb(_ b: Int64) -> String { b >= 1_073_741_824 ? String(format: "%.1f GB", Double(b) / 1_073_741_824) : String(format: "%.0f MB", Double(b) / 1_048_576) }
    var body: some View {
        ScrollView {
            if dl.done.isEmpty && dl.progress.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle").font(.system(size: 44)).foregroundStyle(DW.tx3)
                    Text("ما عندك تنزيلات بعد").font(.cairo(16, .heavy)).foregroundStyle(DW.tx)
                    Text("افتح أيّ فيلم أو حلقة واضغط «تنزيل» — وتشوفه بلا نت.").font(.cairo(13)).foregroundStyle(DW.tx3).multilineTextAlignment(.center)
                }.padding(.top, 70).padding(.horizontal, 30)
            }
            LazyVStack(spacing: 10) {
                ForEach(dl.progress.keys.sorted(), id: \.self) { k in
                    HStack(spacing: 12) {
                        ProgressView(value: dl.progress[k] ?? 0).tint(DW.am)
                        Text("\(Int((dl.progress[k] ?? 0) * 100))٪").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(DW.tx2).frame(width: 44)
                        Button { dl.cancel(k) } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 22)).foregroundStyle(DW.tx3) }.buttonStyle(.plain)
                    }.padding(14).background(DW.s1, in: RoundedRectangle(cornerRadius: 14))
                }
                ForEach(dl.done) { r in
                    HStack(spacing: 12) {
                        Button { Player.offline(r) } label: {
                            HStack(spacing: 12) {
                                Color.clear.frame(width: 64, height: 92).overlay(Img(url: Api.img(r.card.poster))).clipShape(RoundedRectangle(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(r.title).font(.cairo(14.5, .bold)).foregroundStyle(DW.tx).lineLimit(2).multilineTextAlignment(.leading)
                                    if !r.label.isEmpty { Text(r.label).font(.cairo(12, .bold)).foregroundStyle(DW.am) }
                                    Text(mb(r.size)).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(DW.tx3)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "play.circle.fill").font(.system(size: 30)).foregroundStyle(DW.am)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Button { withAnimation { dl.remove(r.key) } } label: { Image(systemName: "trash").font(.system(size: 16)).foregroundStyle(DW.red).frame(width: 40, height: 40) }.buttonStyle(.plain)
                    }
                    .padding(10).background(DW.s1, in: RoundedRectangle(cornerRadius: 14))
                }
            }.padding(16)
            if !dl.done.isEmpty { Text("المجموع: \(mb(dl.totalBytes)) على جهازك").font(.cairo(12)).foregroundStyle(DW.tx3).padding(.bottom, 20) }
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("تنزيلاتي").navigationBarTitleDisplayMode(.inline)
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - بحث أذكى + تسخين التشغيل
// ═══════════════════════════════════════════════════════════════════════════
struct Hit: Identifiable, Hashable { var item: Item; var grp: String; var id: String { item.kind + ":" + item.id } }

extension Api {
    /// أصناف المكتبة (نفس تقسيم بحث الموقع)
    static let groups: [(id: String, name: String, icon: String)] = [
        ("arabic", "عربي", "moon.stars.fill"), ("foreign", "أجنبي", "globe.europe.africa.fill"), ("turkish", "تركي", "cup.and.saucer.fill"),
        ("netflix", "نتفلكس", "play.rectangle.fill"), ("anime", "أنمي", "sparkles"), ("kids", "أطفال", "teddybear.fill"),
        ("asian", "آسيوي", "leaf.fill"), ("indian", "هندي", "music.note"), ("docs", "وثائقي", "binoculars.fill"), ("other", "منوّع", "square.grid.2x2.fill")]
    static func groupName(_ id: String) -> String { groups.first { $0.id == id }?.name ?? id }

    static func searchX(_ q: String) async throws -> [Hit] {
        let d = try await obj("/api/search?q=" + enc(q))
        var seen = Set<String>(), out = [Hit]()
        for o in (d["items"] as? [J]) ?? [] {
            let it = item(o); if it.poster.isEmpty || it.id.isEmpty { continue }
            let k = it.kind + ":" + (str(o, "_sk").isEmpty ? it.title : str(o, "_sk"))
            if seen.insert(k).inserted { out.append(Hit(item: it, grp: str(o, "_g"))) }
            if out.count >= 150 { break }
        }
        return out
    }
    /// تصفّح صنف كامل (صفحة 80 عمل)
    static func browse(_ grp: String, kind: String, off: Int) async throws -> (items: [Item], raw: Int, total: Int) {
        let d = try await obj("/api/search?grp=" + enc(grp) + "&kind=" + kind + "&off=\(off)")
        let arr = (d["items"] as? [J]) ?? []
        return (items(arr), arr.count, (d["total"] as? NSNumber)?.intValue ?? 0)
    }
    static func groupStats() async -> [String: Int] {
        guard let d = try? await obj("/api/search?gstat=1"), let g = d["groups"] as? [String: J] else { return [:] }
        var out = [String: Int]()
        for (k, v) in g { out[k] = ((v["movie"] as? NSNumber)?.intValue ?? 0) + ((v["series"] as? NSNumber)?.intValue ?? 0) }
        return out
    }
    /// «قصدك…؟» — أسماء قريبة لمّا ما نلكي شي
    static func suggest(_ q: String) async -> [String] {
        guard let d = try? await obj("/api/suggest?q=" + enc(q)) else { return [] }
        var seen = Set<String>(), out = [String]()
        for o in (d["items"] as? [J]) ?? [] {
            for k in ["name", "orig"] { let n = str(o, k); if !n.isEmpty, seen.insert(n).inserted { out.append(n) } }
        }
        return Array(out.prefix(6))
    }
    /// نطلب من السيرفر يجهّز العمل قبل ما تضغط تشغيل (mp4 يشتغل مباشرة فما يحتاج)
    static func prewarm(_ list: [Media], series: String = "") {
        var next = [J]()
        for m in list where m.local == nil && !["mp4", "m4v"].contains(m.ext.lowercased()) {
            var o: J = ["id": m.id, "ext": m.ext.lowercased(), "kind": m.kind, "name": m.title]
            if !series.isEmpty { o["series"] = series }
            next.append(o)
        }
        guard !next.isEmpty, let body = try? JSONSerialization.data(withJSONObject: ["next": next]), let u = URL(string: Cfg.base + "/api/prewarm") else { return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = body
        Task { _ = try? await session.data(for: r) }
    }
}

/// طريق التشغيل اللي نجح لعمل معيّن — المرّة الجاية يشتغل فورًا بلا فحوص
enum Route {
    private static let k = "dw_routes"
    static func get(_ key: String) -> String? {
        guard let v = UserDefaults.standard.dictionary(forKey: k)?[key] as? String else { return nil }
        let p = v.split(separator: "|")
        guard p.count == 2, let t = Double(p[1]), Date().timeIntervalSince1970 - t < 86_400 else { return nil }
        return String(p[0])
    }
    static func set(_ key: String, _ r: String) {
        var d = UserDefaults.standard.dictionary(forKey: k) ?? [:]
        if d.count > 300 { d = [:] }
        d[key] = r + "|" + String(Int(Date().timeIntervalSince1970))
        UserDefaults.standard.set(d, forKey: k)
    }
    static func clear(_ key: String) {
        var d = UserDefaults.standard.dictionary(forKey: k) ?? [:]
        d.removeValue(forKey: key); UserDefaults.standard.set(d, forKey: k)
    }
}
