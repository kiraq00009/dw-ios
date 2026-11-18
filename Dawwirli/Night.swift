import SwiftUI
import AVKit
import UserNotifications

// MARK: - 🌙 سهرة دورلي: تصويت على ٣ أفلام ← عدّاد ← الفائز ينعرض للكلّ بنفس اللحظة + دردشة + تقييم
// نفس نقاط الموقع والأندرويد: /api/night · vote · remind · rate · join · say · stream (SSE)

struct NightCand: Identifiable, Hashable { var i: Int; var id: String; var name: String; var poster: String; var ext: String; var votes: Int; var dur: Int
    var title: String { Api.clean(name) } }
struct NightRate: Hashable { var date: String; var id: String; var name: String; var poster: String; var my: Int }
struct NightState {
    var on = false, phase = "wait", date = "", now = 0.0, voteEnd = 0.0, start = 0.0, voteAt = "", startAt = ""
    var cands: [NightCand] = [], total = 0, my: Int? = nil, win: Int? = nil, watching = 0, rem = false
    var rate: NightRate? = nil
    var winner: NightCand? { win.flatMap { w in cands.first { $0.i == w } } }
    /// مدّة الفلم بالثواني (نفس منطق السيرفر: إذا المدّة مو معقولة ٩٠٠٠)
    var dur: Double { let d = winner?.dur ?? 0; return (d > 1200 && d < 14400) ? Double(d) : 9000 }
}

enum NightApi {
    static func parse(_ o: J) -> NightState {
        var s = NightState()
        s.on = (o["on"] as? Bool) ?? false; s.phase = Api.str(o, "phase"); s.date = Api.str(o, "date")
        s.now = (o["now"] as? NSNumber)?.doubleValue ?? 0; s.voteEnd = (o["voteEnd"] as? NSNumber)?.doubleValue ?? 0
        s.start = (o["start"] as? NSNumber)?.doubleValue ?? 0; s.voteAt = Api.str(o, "voteAt"); s.startAt = Api.str(o, "startAt")
        s.cands = ((o["cands"] as? [J]) ?? []).map { c in
            NightCand(i: (c["i"] as? Int) ?? 0, id: Api.str(c, "id"), name: Api.str(c, "name"), poster: Api.str(c, "poster"),
                      ext: Api.str(c, "ext").isEmpty ? "mp4" : Api.str(c, "ext"), votes: (c["votes"] as? Int) ?? 0, dur: (c["dur"] as? Int) ?? 0) }
        s.total = (o["total"] as? Int) ?? 0; s.my = o["my"] as? Int; s.win = o["win"] as? Int
        s.watching = (o["watching"] as? Int) ?? 0; s.rem = (o["rem"] as? Bool) ?? false
        if let r = o["rate"] as? J { s.rate = NightRate(date: Api.str(r, "date"), id: Api.str(r, "id"), name: Api.str(r, "name"), poster: Api.str(r, "poster"), my: (r["my"] as? Int) ?? 0) }
        return s
    }
    static func state() async -> NightState? {
        guard let o = try? await Api.fresh("/api/night?dev=" + Api.enc(Api.dev)), (o["ok"] as? Bool) == true else { return nil }
        let s = parse(o); NightClock.sync(s.now); return s
    }
    /// POST يرجّع الجواب حتى لو الحالة 4xx (رسائل الخطأ من السيرفر بالعربي)
    static func post(_ path: String, _ body: J) async -> J {
        guard let u = URL(string: Cfg.base + path) else { return [:] }
        var b = body; b["dev"] = Api.dev
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        guard let res = try? await Api.session.data(for: r) else { return ["ok": false, "msg": "ما گدرنا نوصل للسيرفر"] }
        let d = res.0
        return ((try? JSONSerialization.jsonObject(with: d)) as? J) ?? [:]
    }
}

/// فرق ساعة الجهاز عن السيرفر — حتى العرض يكون بنفس اللحظة للكلّ
enum NightClock {
    static var off = 0.0
    static func sync(_ server: Double) { if server > 0 { off = server - Date().timeIntervalSince1970 * 1000 } }
    static var now: Double { Date().timeIntervalSince1970 * 1000 + off }
}

/// «ذكّرني»: إشعار محلّي قبل العرض بربع ساعة (يشتغل حتى لو التطبيق مسكّر، بلا سيرفر إشعارات)
enum NightRemind {
    static let id = "dw-night"
    static var on: Bool { get { UserDefaults.standard.bool(forKey: "dw_nt_rem") } set { UserDefaults.standard.set(newValue, forKey: "dw_nt_rem") } }
    static func enable() async -> Bool {
        let c = UNUserNotificationCenter.current()
        let ok = (try? await c.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if !ok { return false }
        on = true; _ = await NightApi.post("/api/night/remind", ["on": true, "plat": "ios"]); return true
    }
    static func disable() async {
        on = false; UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        _ = await NightApi.post("/api/night/remind", ["on": false])
    }
    /// يرتّب الإشعار حسب موعد العرض الجاي (ينادى بكلّ تحديث للحالة)
    static func schedule(_ s: NightState) {
        guard on, s.on, s.start > 0 else { return }
        let fire = (s.start - NightClock.off) / 1000 - 15 * 60
        if fire < Date().timeIntervalSince1970 + 5 { return }
        let c = UNMutableNotificationContent()
        c.title = "🌙 سهرة دورلي تبدي بعد ربع ساعة"
        c.body = (s.winner.map { $0.title + " · " } ?? "") + "الكلّ يشوفه سوا. ادخل وخلّي مكانك محجوز"
        c.sound = .default
        let t = UNTimeIntervalNotificationTrigger(timeInterval: fire - Date().timeIntervalSince1970, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: t))
    }
}

private let arDigits: [Character] = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"]
func arN(_ s: String) -> String { String(s.map { c in c.wholeNumberValue.map { arDigits[$0] } ?? c }) }
func arN(_ n: Int) -> String { arN(String(n)) }
private func ntClock(_ ms: Double) -> String {
    let t = max(0, Int(ms / 1000)), h = t / 3600, m = (t % 3600) / 60, s = t % 60
    return arN(h > 0 ? String(format: "%02d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s))
}

// MARK: - بطاقة السهرة بالرئيسيّة
struct NightBanner: View {
    @State private var s: NightState? = nil
    @State private var busy = false
    @State private var toast: String? = nil
    @State private var terms = false
    @State private var remOn = NightRemind.on
    @Environment(\.scenePhase) private var scene

    var body: some View {
        Group {
            if let s, s.on, !s.cands.isEmpty, s.phase != "wait", s.phase != "off" { card(s) }
        }
        .task { await load(); while !Task.isCancelled { try? await Task.sleep(nanoseconds: 30_000_000_000); await load() } }
        .onChange(of: scene) { p in if p == .active { Task { await load() } } }
        .sheet(isPresented: $terms) { if let s { NightTerms(s: s) { chat in terms = false; NightEnter.go(s, chat: chat) } } }
    }

    private func load() async {
        guard let n = await NightApi.state() else { return }
        s = n; NightRemind.schedule(n)
        if n.rem != remOn && !NightRemind.on { remOn = n.rem }
    }

    @ViewBuilder private func card(_ s: NightState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("🌙").font(.system(size: 20))
                Text(s.phase == "vote" ? "سهرة دورلي — اختار فلم الليلة" : s.phase == "live" ? "سهرة دورلي — يُعرض هسّه" : "فلم سهرة الليلة")
                    .font(.cairo(17, .bold)).foregroundStyle(DW.tx)
                Spacer()
                if s.phase == "vote" { Text(arN(s.total) + " صوت").font(.cairo(12)).foregroundStyle(DW.tx3) }
                if s.phase == "live" { HStack(spacing: 5) { Circle().fill(DW.red).frame(width: 7, height: 7); Text(arN(s.watching) + " يشاهدون").font(.cairo(12, .semibold)).foregroundStyle(DW.tx2) } }
            }
            if s.phase == "vote" {
                Text("اللي ياخذ أكثر أصوات ينعرض الساعة \(arN(s.startAt)) بالليل، والكلّ يشوفه سوا ويحچون بالدردشة.")
                    .font(.cairo(13)).foregroundStyle(DW.tx2).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) { ForEach(s.cands) { c in voteCard(s, c) } }
                countdown("التصويت يسدّ بعد", s.voteEnd)
            } else if let w = s.winner {
                HStack(alignment: .top, spacing: 12) {
                    Color.clear.frame(width: 96).aspectRatio(2/3, contentMode: .fit)
                        .overlay(Img(url: Api.img(w.poster))).clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 8) {
                        Text(w.title).font(.cairo(16, .bold)).foregroundStyle(DW.tx).lineLimit(2)
                        if s.phase == "soon" { countdown("يبدي العرض بعد", s.start) }
                        else {
                            TimelineView(.periodic(from: .now, by: 30)) { _ in
                                let el = max(0, (NightClock.now - s.start) / 1000)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("مرّ \(arN(Int(el / 60))) دقيقة من \(arN(Int(s.dur / 60)))").font(.cairo(12)).foregroundStyle(DW.tx3)
                                    GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(DW.s2); Capsule().fill(DW.am).frame(width: g.size.width * min(1, el / s.dur)) } }.frame(height: 5)
                                }
                            }
                            Button { enter(s) } label: {
                                Label("ادخل للمشاهدة", systemImage: "play.fill").font(.cairo(15, .bold)).foregroundStyle(DW.onAm)
                                    .frame(maxWidth: .infinity).frame(height: 44).background(DW.accGrad, in: RoundedRectangle(cornerRadius: 12))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            if s.phase != "live" { remButton() }
            if let r = s.rate { rateStrip(r) }
            if let t = toast { Text(t).font(.cairo(12.5, .semibold)).foregroundStyle(DW.am2).transition(.opacity) }
        }
        .padding(16)
        .background(LinearGradient(colors: [Color(hex: 0x2A1A20), DW.s1], startPoint: .topTrailing, endPoint: .bottomLeading), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(DW.line))
        .padding(.horizontal, 16).padding(.top, 18)
    }

    private func voteCard(_ s: NightState, _ c: NightCand) -> some View {
        let p = s.total > 0 ? Double(c.votes) / Double(s.total) : 0, mine = s.my == c.i, voted = s.my != nil
        return Button { vote(c.i) } label: {
            VStack(spacing: 6) {
                Color.clear.aspectRatio(2/3, contentMode: .fit).overlay(Img(url: Api.img(c.poster)))
                    .overlay(LinearGradient(colors: [Color.clear, Color.black.opacity(0.75)], startPoint: .center, endPoint: .bottom))
                    .overlay(alignment: .bottom) {
                        Text(mine ? "صوتك ✓" : voted ? arN(Int((p * 100).rounded())) + "٪" : "صوّت")
                            .font(.cairo(12.5, .bold)).foregroundStyle(mine ? DW.onAm : DW.tx)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(mine ? AnyShapeStyle(DW.am) : AnyShapeStyle(Color.black.opacity(0.55)), in: Capsule()).padding(.bottom, 8)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(mine ? DW.am : Color.clear, lineWidth: 2))
                if voted { GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(DW.s2); Capsule().fill(mine ? DW.am : DW.tx3).frame(width: g.size.width * p) } }.frame(height: 4) }
                Text(c.title).font(.cairo(12, .semibold)).foregroundStyle(DW.tx2).lineLimit(1)
            }
        }.buttonStyle(.plain).disabled(busy)
    }

    private func countdown(_ label: String, _ to: Double) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: 8) {
                Text(label).font(.cairo(12.5)).foregroundStyle(DW.tx3)
                Text(ntClock(to - NightClock.now)).font(.cairo(20, .bold)).monospacedDigit().foregroundStyle(DW.tx)
            }
        }
    }

    private func remButton() -> some View {
        Button {
            Task {
                if remOn { await NightRemind.disable(); remOn = false; flash("انطفى التذكير") }
                else if await NightRemind.enable() { remOn = true; if let s { NightRemind.schedule(s) }; flash("راح يوصلك إشعار قبل العرض بربع ساعة") }
                else { flash("فعّل إشعارات دورلي من إعدادات الآيفون حتى يوصلك التذكير") }
            }
        } label: {
            Label(remOn ? "راح نذكّرك قبل العرض" : "ذكّرني قبل العرض", systemImage: remOn ? "bell.fill" : "bell")
                .font(.cairo(14, .semibold)).foregroundStyle(remOn ? Color(hex: 0xF6CB6E) : DW.tx)
                .padding(.horizontal, 16).frame(height: 40)
                .background(remOn ? Color(hex: 0xF6CB6E).opacity(0.12) : DW.s2, in: Capsule())
                .overlay(Capsule().stroke(remOn ? Color(hex: 0xF6CB6E).opacity(0.5) : DW.line))
        }.buttonStyle(.plain)
    }

    @ViewBuilder private func rateStrip(_ r: NightRate) -> some View {
        HStack(spacing: 10) {
            Text(r.my != 0 ? "شكرًا 🍿 تقييمك يساعدنا نختار أحسن" : "شلون كان فلم السهرة «\(Api.clean(r.name))»؟").font(.cairo(13, .semibold)).foregroundStyle(DW.tx2).lineLimit(2)
            Spacer(minLength: 4)
            if r.my == 0 {
                Button { rate(1) } label: { Text("👍").font(.system(size: 18)).frame(width: 44, height: 38).background(DW.s2, in: Capsule()) }.buttonStyle(.plain)
                Button { rate(-1) } label: { Text("👎").font(.system(size: 18)).frame(width: 44, height: 38).background(DW.s2, in: Capsule()) }.buttonStyle(.plain)
            }
        }
        .padding(10).background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 14))
    }

    private func flash(_ t: String) { withAnimation { toast = t }; DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { if toast == t { withAnimation { toast = nil } } } }
    private func vote(_ i: Int) {
        busy = true
        Task { let r = await NightApi.post("/api/night/vote", ["i": i]); busy = false
            if (r["ok"] as? Bool) == true { s = NightApi.parse(r); UIImpactFeedbackGenerator(style: .medium).impactOccurred(); flash("✓ وصل صوتك") }
            else { flash(Api.str(r, "msg").isEmpty ? "ما نجح، جرّب مرّة ثانية" : Api.str(r, "msg")) } }
    }
    private func rate(_ v: Int) {
        Task { let r = await NightApi.post("/api/night/rate", ["v": v])
            if (r["ok"] as? Bool) == true { s?.rate?.my = v; flash("شكرًا 🍿") } else { flash(Api.str(r, "msg")) } }
    }
    private func enter(_ s: NightState) {
        if UserDefaults.standard.string(forKey: "dw_nt_ok") == s.date { NightEnter.go(s, chat: UserDefaults.standard.bool(forKey: "dw_nt_chat")) }
        else { terms = true }
    }
}

/// الشروط + الاسم مرّة باليوم (أو «أشاهد بس، بلا دردشة»)
struct NightTerms: View {
    let s: NightState; let done: (Bool) -> Void
    @AppStorage("dw_chat_name") private var name = ""
    @State private var err: String? = nil
    @State private var busy = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("قبل ما تدخل 🌙").font(.cairo(22, .bold)).foregroundStyle(DW.tx)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(["الفلم يشتغل للكلّ بنفس اللحظة، ما تكدر تقدّم أو ترجع.", "الدردشة عامّة: لا سبّ، لا دين، لا سياسة، لا روابط أو أرقام.", "الرسالة اللي بيها مخالفة ما تنزل، وتكرارها يكتمك.", "تكدر تبلّغ عن رسالة إذا شفت شي مو زين."], id: \.self) { t in
                    HStack(alignment: .top, spacing: 8) { Text("•").foregroundStyle(DW.am); Text(t).font(.cairo(14)).foregroundStyle(DW.tx2).fixedSize(horizontal: false, vertical: true) }
                }
            }
            TextField("", text: $name, prompt: Text("اسمك بالدردشة").foregroundColor(DW.tx3))
                .font(.cairo(16)).foregroundStyle(DW.tx).padding(.horizontal, 14).frame(height: 48)
                .background(DW.s2, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(err == nil ? DW.line : DW.red))
            if let err { Text(err).font(.cairo(13, .semibold)).foregroundStyle(DW.red) }
            Button { join() } label: {
                Text(busy ? "لحظة…" : "موافق، ادخل").font(.cairo(16, .bold)).foregroundStyle(DW.onAm).frame(maxWidth: .infinity).frame(height: 50).background(DW.accGrad, in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain).disabled(busy)
            Button { UserDefaults.standard.set(s.date, forKey: "dw_nt_ok"); UserDefaults.standard.set(false, forKey: "dw_nt_chat"); done(false) } label: {
                Text("أشاهد بس، بلا دردشة").font(.cairo(15, .semibold)).foregroundStyle(DW.tx2).frame(maxWidth: .infinity).frame(height: 44)
            }.buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .padding(22).background(DW.bg.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .environment(\.layoutDirection, .rightToLeft)
    }
    private func join() {
        let n = name.trimmingCharacters(in: .whitespaces); if n.count < 2 { err = "اكتب اسم من حرفين أو أكثر"; return }
        busy = true
        Task { let r = await NightApi.post("/api/night/join", ["name": n]); busy = false
            if (r["ok"] as? Bool) == true { name = Api.str(r, "name").isEmpty ? n : Api.str(r, "name"); UserDefaults.standard.set(s.date, forKey: "dw_nt_ok"); UserDefaults.standard.set(true, forKey: "dw_nt_chat"); done(true) }
            else { err = Api.str(r, "msg").isEmpty ? "ما نجح، جرّب مرّة ثانية" : Api.str(r, "msg") } }
    }
}

@MainActor
enum NightEnter {
    static func go(_ s: NightState, chat: Bool) {
        guard let w = s.winner else { return }
        Player.present(NightPlayerVC(state: s, cand: w, chat: chat))
    }
}

// MARK: - مشغّل السهرة: بلا تقديم/ترجيع، يلحك اللحظة الحيّة، دردشة فوق الصورة، وتقييم بالآخر
final class NightPlayerVC: AVPlayerViewController {
    private let st: NightState; private let cand: NightCand; private let chatOn: Bool
    private var timer: Timer?; private var statusObs: NSKeyValueObservation?; private var rateObs: NSKeyValueObservation?
    private var ready = false, asked = false, supUntil = 0.0
    private let box = UIStackView(), badge = UILabel(), chatBtn = UIButton(type: .system), toastL = UILabel()
    private var sse: Task<Void, Never>?
    private var seen = Set<Int>()

    init(state: NightState, cand: NightCand, chat: Bool) { st = state; self.cand = cand; chatOn = chat; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }

    private var livePos: Double { max(0, (NightClock.now - st.start) / 1000) }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        requiresLinearPlayback = true          // ما ينسحب الشريط: السهرة للكلّ بنفس اللحظة
        allowsPictureInPicturePlayback = true
        player = AVPlayer()
        asked = (st.rate?.my ?? 0) != 0
        // فقاعات الدردشة (تحت يسار) — ما تمسك اللمس
        box.axis = .vertical; box.spacing = 6; box.alignment = .leading; box.isUserInteractionEnabled = false
        box.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(box)
        // شارة «مباشر للكلّ» + عدد المشاهدين
        badge.font = DWFont.ui(13); badge.textColor = .white; badge.backgroundColor = UIColor(red: 0.89, green: 0.27, blue: 0.36, alpha: 0.9)
        badge.layer.cornerRadius = 12; badge.clipsToBounds = true; badge.textAlignment = .center
        badge.text = "  🌙 مباشر للكلّ  "; badge.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(badge)
        toastL.font = DWFont.ui(15); toastL.textColor = .white; toastL.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        toastL.layer.cornerRadius = 16; toastL.clipsToBounds = true; toastL.textAlignment = .center; toastL.numberOfLines = 0; toastL.alpha = 0
        toastL.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(toastL)
        var cfg = UIButton.Configuration.filled()
        cfg.image = UIImage(systemName: "bubble.left.and.bubble.right.fill"); cfg.title = "اكتب"; cfg.imagePadding = 6
        cfg.baseForegroundColor = .white; cfg.baseBackgroundColor = UIColor.black.withAlphaComponent(0.5); cfg.cornerStyle = .capsule
        chatBtn.configuration = cfg; chatBtn.translatesAutoresizingMaskIntoConstraints = false
        chatBtn.addAction(UIAction { [weak self] _ in self?.compose() }, for: .touchUpInside)
        chatBtn.isHidden = !chatOn; view.addSubview(chatBtn)
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            box.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 16), box.bottomAnchor.constraint(equalTo: g.bottomAnchor, constant: -84),
            box.widthAnchor.constraint(lessThanOrEqualToConstant: 340),
            badge.topAnchor.constraint(equalTo: g.topAnchor, constant: 14), badge.centerXAnchor.constraint(equalTo: g.centerXAnchor), badge.heightAnchor.constraint(equalToConstant: 24),
            chatBtn.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -14), chatBtn.topAnchor.constraint(equalTo: g.topAnchor, constant: 58),
            toastL.centerXAnchor.constraint(equalTo: g.centerXAnchor), toastL.centerYAnchor.constraint(equalTo: g.centerYAnchor),
            toastL.widthAnchor.constraint(lessThanOrEqualTo: g.widthAnchor, constant: -60), toastL.heightAnchor.constraint(greaterThanOrEqualToConstant: 34)])
        Task { @MainActor in await self.openSource() }
        timer = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { [weak self] _ in self?.loop() }
        // رجع من إيقاف ⇒ يلحك الكلّ
        rateObs = player?.observe(\.timeControlStatus, options: [.old, .new]) { [weak self] p, ch in
            DispatchQueue.main.async { if ch.oldValue == .paused && p.timeControlStatus != .paused { self?.snap("رجعناك ويّا الكلّ") } }
        }
        startSSE()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isBeingDismissed { timer?.invalidate(); sse?.cancel(); player?.pause(); player?.replaceCurrentItem(with: nil) }
    }

    /// المصدر: الفلم الفائز نازل على سيرفرنا قبل العرض ⇒ mp4 مباشر؛ غيره نسخة محوّلة (/vodx) أو /hlsvod
    private func openSource() async {
        let ext = cand.ext.lowercased(), q = "kind=movie&id=\(Api.enc(cand.id))&ext=\(Api.enc(ext))"
        var url = Cfg.base + "/vod?" + q
        if ext != "mp4" {
            if await Self.code(Cfg.base + "/vodx?" + q + "&probe=1") / 100 == 2 { url = Cfg.base + "/vodx?" + q }
            else if await Self.code(Cfg.base + "/raw?" + q) == 422 { url = Cfg.base + "/vod?kind=movie&id=\(Api.enc(cand.id))&ext=mp4" }
            else { url = Cfg.base + "/hlsvod/movie_\(cand.id)_\(ext)/master.m3u8" }
        }
        guard let u = URL(string: url) else { return }
        let it = AVPlayerItem(url: u)
        let md = AVMutableMetadataItem(); md.identifier = .commonIdentifierTitle; md.value = ("🌙 " + cand.title) as NSString; md.extendedLanguageTag = "und"
        it.externalMetadata = [md]
        statusObs = it.observe(\.status) { [weak self] i, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if i.status == .readyToPlay && !self.ready { self.ready = true; self.seekLive(); self.player?.playImmediately(atRate: 1) }
                else if i.status == .failed { self.flash("الخطّ مشغول هسه — نحاول مرّة ثانية…"); DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.ready = false; Task { await self?.openSource() } } }
            }
        }
        player?.replaceCurrentItem(with: it)
    }
    private static func code(_ url: String) async -> Int {
        guard let u = URL(string: url) else { return 0 }
        var r = URLRequest(url: u); r.timeoutInterval = 12; r.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        return ((try? await Api.session.data(for: r))?.1 as? HTTPURLResponse)?.statusCode ?? 0
    }

    private var fileDur: Double { let d = player?.currentItem?.duration.seconds ?? 0; return d.isFinite && d > 0 ? d : st.dur }
    private func seekLive() {
        var lp = livePos; if lp > fileDur - 1 { lp = max(0, fileDur - 1) }
        supUntil = Date().timeIntervalSince1970 + 2
        player?.seek(to: CMTime(seconds: lp, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: CMTime(seconds: 1, preferredTimescale: 600))
    }
    private func snap(_ why: String?) {
        guard ready, Date().timeIntervalSince1970 > supUntil, let p = player else { return }
        var lp = livePos; if lp > fileDur - 1 { lp = max(0, fileDur - 1) }
        if abs(p.currentTime().seconds - lp) > 8 { seekLive(); if let why { flash(why) } }
    }
    private func loop() {
        guard ready, let p = player else { return }
        if p.timeControlStatus != .paused { snap(nil) }
        let d = fileDur
        if !asked && p.currentTime().seconds > d - min(240, d / 10) { askRate() }
        if livePos > d + 60 && !asked { askRate() }
    }

    private func askRate() {
        asked = true
        let a = UIAlertController(title: "شلون كان فلم السهرة؟", message: "تقييمك يساعدنا نختار أفلام السهرات الجاية", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "👍 عجبني", style: .default) { [weak self] _ in self?.rate(1) })
        a.addAction(UIAlertAction(title: "👎 ما عجبني", style: .default) { [weak self] _ in self?.rate(-1) })
        a.addAction(UIAlertAction(title: "بعدين", style: .cancel))
        present(a, animated: true)
    }
    private func rate(_ v: Int) { Task { @MainActor in let r = await NightApi.post("/api/night/rate", ["v": v]); flash((r["ok"] as? Bool) == true ? "شكرًا 🍿 تقييمك يساعدنا نختار أحسن" : Api.str(r, "msg")) } }

    // ═══ الدردشة ═══
    private func compose() {
        let a = UIAlertController(title: "اكتب للكلّ", message: nil, preferredStyle: .alert)
        a.addTextField { t in t.placeholder = "رسالتك…"; t.textAlignment = .right }
        a.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        a.addAction(UIAlertAction(title: "دزّ", style: .default) { [weak self, weak a] _ in
            let t = a?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""; if !t.isEmpty { self?.send(t) } })
        present(a, animated: true)
    }
    private func send(_ t: String) {
        let name = UserDefaults.standard.string(forKey: "dw_chat_name") ?? ""
        Task { @MainActor in
            let r = await NightApi.post("/api/night/say", ["text": t, "name": name])
            if (r["ok"] as? Bool) != true { flash(Api.str(r, "msg").isEmpty ? "ما نزلت الرسالة" : Api.str(r, "msg")) }
        }
    }
    private func startSSE() {
        sse = Task { [weak self] in
            while !Task.isCancelled {
                guard let u = URL(string: Cfg.base + "/api/night/stream?dev=" + Api.enc(Api.dev)) else { return }
                var r = URLRequest(url: u); r.timeoutInterval = 3600; r.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                if let res = try? await URLSession.shared.bytes(for: r) {
                    do { for try await line in res.0.lines {
                        if Task.isCancelled { return }
                        guard line.hasPrefix("data: "), let d = line.dropFirst(6).data(using: .utf8), let o = (try? JSONSerialization.jsonObject(with: d)) as? J else { continue }
                        await MainActor.run { self?.event(o) }
                    } } catch {}
                }
                try? await Task.sleep(nanoseconds: 4_000_000_000)
            }
        }
    }
    private func event(_ o: J) {
        switch Api.str(o, "t") {
        case "hist": for m in ((o["ms"] as? [J]) ?? []).suffix(4) { bubble(m, fade: true) }; count(o)
        case "m": if let m = o["m"] as? J { bubble(m, fade: true) }
        case "del": if let id = o["id"] as? Int { box.arrangedSubviews.first { $0.tag == id }?.removeFromSuperview() }
        case "n": count(o)
        default: break
        }
    }
    private func count(_ o: J) { if let n = o["n"] as? Int, n > 0 { badge.text = "  🌙 مباشر للكلّ · \(arN(n)) يشاهدون  " } }
    private func bubble(_ m: J, fade: Bool) {
        let id = (m["id"] as? Int) ?? 0; if id > 0 && !seen.insert(id).inserted { return }
        let off = (m["o"] as? Int) == 1, me = (m["me"] as? Bool) == true
        let l = PaddedLabel(); l.tag = id; l.numberOfLines = 3
        let s = NSMutableAttributedString(string: Api.str(m, "n") + "  ", attributes: [.font: DWFont.ui(13.5), .foregroundColor: off ? UIColor(red: 0.96, green: 0.8, blue: 0.43, alpha: 1) : (me ? UIColor(red: 0.94, green: 0.42, blue: 0.49, alpha: 1) : UIColor(red: 0.96, green: 0.8, blue: 0.43, alpha: 0.85))])
        s.append(NSAttributedString(string: Api.str(m, "x"), attributes: [.font: DWFont.ui(14, bold: false), .foregroundColor: UIColor.white]))
        l.attributedText = s; l.textAlignment = .right
        l.backgroundColor = off ? UIColor(red: 0.35, green: 0.25, blue: 0.08, alpha: 0.8) : UIColor.black.withAlphaComponent(0.55)
        l.layer.cornerRadius = 12; l.clipsToBounds = true
        box.addArrangedSubview(l)
        while box.arrangedSubviews.count > 5 { box.arrangedSubviews.first?.removeFromSuperview() }
        if fade { DispatchQueue.main.asyncAfter(deadline: .now() + 12) { UIView.animate(withDuration: 0.4, animations: { l.alpha = 0 }) { _ in l.removeFromSuperview() } } }
    }
    private func flash(_ t: String) {
        toastL.text = "  " + t + "  "; UIView.animate(withDuration: 0.2) { self.toastL.alpha = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in if self?.toastL.text == "  " + t + "  " { UIView.animate(withDuration: 0.3) { self?.toastL.alpha = 0 } } }
    }
}

final class PaddedLabel: UILabel {
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: UIEdgeInsets(top: 6, left: 10, bottom: 6, right: 10))) }
    override var intrinsicContentSize: CGSize { let s = super.intrinsicContentSize; return CGSize(width: s.width + 20, height: s.height + 12) }
}
