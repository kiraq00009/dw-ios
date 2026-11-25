import SwiftUI
import AVKit

/// ═══ البثّ المباشر — «تلفزيون داخل التطبيق» ═══
/// نفس قسم التلفزيون بالموقع وتطبيق الأندرويد: شاشة تشغّل القناة بمكانها فوق + دليل تحتها
/// (مختارة بلقطات حيّة / عربي / أجنبي + بحث)، ويتذكّر آخر قناة.
/// مشغّل واحد بس عبر /hls بسيرفرنا، ويوقف لمّا تطلع من القسم.
struct LiveData { var ar: [LiveGroup]; var fr: [LiveGroup]; var picks: [LiveGroup]; var onAir: [Channel] }

/// مصدر قسم المباشر: قنوات التلفزيون مثل الموقع (الرياضة المختارة)، أو الدليل القديم إذا القسم مو مفعّل بالسيرفر
enum LiveSource { case sports([TVChannel]), guide(LiveData) }

struct LiveView: View {
    /// true بس لمّا تبويب «مباشر» هو الظاهر — قبلها ما نشغّل ولا نفتح اتّصال
    var active = true
    var body: some View {
        Loader(load: { () async throws -> LiveSource in
            if let s = await Api.tvSports() { return .sports(s) }
            async let all = Api.live()
            async let p = Api.livePicks()
            async let b = Api.liveBanner()
            let (ar, fr) = try await all
            return .guide(LiveData(ar: ar, fr: fr, picks: await p, onAir: await b))
        }, stale: { Api.tvSportsStale().map { LiveSource.sports($0) } }) { src in
            switch src {
            case .sports(let list): SportsTV(list: list, active: active)
            case .guide(let d): LiveTV(d: d, active: active)
            }
        }
        .background(DWBackground().ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// يغلّف مشغّل آبل (أزرار التشغيل + ملء الشاشة + صورة داخل صورة + AirPlay)
private struct PlayerBox: UIViewControllerRepresentable {
    let player: AVPlayer
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = player; vc.allowsPictureInPicturePlayback = true
        vc.view.backgroundColor = .black
        return vc
    }
    func updateUIViewController(_ vc: AVPlayerViewController, context: Context) { if vc.player !== player { vc.player = player } }
}

@MainActor
private final class LiveEngine: ObservableObject {
    let player = AVPlayer()
    @Published var failed = false
    @Published var ready = false
    /// صرنا على قناة الاحتياط (الأصليّة ما اشتغلت)
    @Published var onBackup = false
    /// البثّ يحتاج حساب: ماكو تسجيل دخول ⇒ نعرض زرّ الدخول بدل المشغّل
    @Published var needLogin = false
    /// جودة البثّ: false = خفيف 480p (أثبت على النت الضعيف)
    @Published var hd = UserDefaults.standard.bool(forKey: "dw_live_hd")
    private var lowFail = false              // الخفيف ما اشتغل لهالقناة ⇒ العاديّ
    private var lastCh: Channel?, lastBk: String?
    func toggleHD() {
        hd.toggle(); UserDefaults.standard.set(hd, forKey: "dw_live_hd")
        if let c = lastCh { play(c, backup: lastBk) }
    }
    private var obs: NSKeyValueObservation?
    private var gen = 0
    private var attempt = 0

    func play(_ ch: Channel, backup: String? = nil) {
        gen += 1
        failed = false; ready = false; onBackup = false; lowFail = false; lastCh = ch; lastBk = backup
        needLogin = !Account.shared.signedIn
        if needLogin { player.pause(); player.replaceCurrentItem(with: nil); return }
        // بدونها الصوت ينكتم إذا زرّ الصامت مفعّل بالآيفون
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        open(ch.id, my: gen, backup: backup)
    }

    /// يفتح القناة؛ إذا فشلت أو علگت وعدها احتياط ⇒ ينتقل له تلقائيًّا مرّة وحدة (مثل الموقع)
    private func open(_ id: String, my: Int, backup: String?) {
        attempt += 1; let a = attempt
        // قناة عالقة بلا خطأ (المزوّد ما يردّ) ⇒ ننتقل للاحتياط بعد ١٢ث، وبلا احتياط نعرض «ما تشتغل» بعد ٢٥ث
        DispatchQueue.main.asyncAfter(deadline: .now() + (!hd && !lowFail ? 9 : (backup == nil ? 25 : 12))) { [weak self] in
            Task { @MainActor in
                guard let self, my == self.gen, a == self.attempt, !self.ready else { return }
                if !self.hd && !self.lowFail { self.lowFail = true; self.open(id, my: my, backup: backup); return }
                if let b = backup { self.onBackup = true; self.open(b, my: my, backup: nil) }
                else { self.failed = true; self.player.pause() }
            }
        }
        guard let u = Account.shared.liveURL(id, hd: hd || lowFail) else { needLogin = true; return }
        let item = AVPlayerItem(url: u)
        obs = item.observe(\.status) { [weak self] it, _ in
            Task { @MainActor in
                guard let self, my == self.gen, a == self.attempt else { return }
                if it.status == .readyToPlay { self.ready = true; self.player.play() }
                else if it.status == .failed {
                    if !self.hd && !self.lowFail { self.lowFail = true; self.open(id, my: my, backup: backup); return }
                    if let b = backup { self.onBackup = true; self.open(b, my: my, backup: nil) } else { self.failed = true }
                }
            }
        }
        player.replaceCurrentItem(with: item)
        player.play()
    }
    func stop() { gen += 1; obs = nil; player.pause(); player.replaceCurrentItem(with: nil) }
}

/// لقطة حيّة من القناة فوق اللوغو — إذا ما وصلت تبقى البلاطة باللوغو (بلا مربّع فارغ)
private struct Snap: View {
    let url: URL?
    @State private var ui: UIImage? = nil
    var body: some View {
        Group {
            if let i = ui { Image(uiImage: i).resizable().aspectRatio(contentMode: .fill) } else { Color.clear }
        }
        .task(id: url) {
            guard let u = url else { return }
            if let i = await ImgCache.shared.load(u), !Task.isCancelled { ui = i }
        }
    }
}

/// ═══ التلفزيون مثل الموقع: شاشة فوق + بلاطات القنوات بلقطات حيّة تحت ═══
private struct SportsTV: View {
    let list: [TVChannel]
    let active: Bool
    @StateObject private var eng = LiveEngine()
    @ObservedObject private var acc = Account.shared
    @EnvironmentObject private var store: Store
    @State private var showAcc = false
    @Environment(\.scenePhase) private var phase
    @AppStorage("dw_tv_last") private var lastId = ""
    @State private var cur: TVChannel? = nil
    @State private var snapTick = 0
    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    private let refresh = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    private func name(_ c: Channel) -> String { let n = Api.clean(c.name); return n.isEmpty ? c.name : n }
    private func play(_ c: TVChannel) { eng.play(c.ch, backup: c.backup) }
    private func pick(_ c: TVChannel) {
        if c.id == cur?.id { if eng.failed { play(c) }; return }
        cur = c; lastId = c.id
        if active { play(c) }
    }
    private func step(_ dir: Int) {
        guard !list.isEmpty else { return }
        let i = list.firstIndex { $0.id == cur?.id } ?? -dir
        pick(list[((i + dir) % list.count + list.count) % list.count])
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black
                PlayerBox(player: eng.player)
                if eng.needLogin {
                    VStack(spacing: 10) {
                        Text("البثّ المباشر للمسجّلين بدورلي").font(.cairo(15, .bold)).foregroundStyle(DW.tx)
                        Text("سجّل دخولك أو سوّي حساب مجّاني بثواني").font(.cairo(12)).foregroundStyle(DW.tx2)
                        ChipView(title: "سجّل دخول أو سوّي حساب", on: true) { showAcc = true }
                    }.padding().background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                } else if eng.failed {
                    VStack(spacing: 10) {
                        Text("هذي القناة ما تشتغل هسه").font(.cairo(15, .bold)).foregroundStyle(DW.tx)
                        HStack(spacing: 8) {
                            ChipView(title: "إعادة المحاولة", on: false) { if let c = cur { play(c) } }
                            ChipView(title: "القناة التالية", on: true) { step(1) }
                        }
                    }.padding().background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                } else if !eng.ready && cur != nil {
                    VStack(spacing: 8) {
                        ProgressView().tint(DW.am).scaleEffect(1.3)
                        Text(eng.onBackup ? "القناة الأصليّة ما ردّت — نفتح الاحتياط…" : "جارِ فتح القناة… البثّ المباشر ياخذ ثواني")
                            .font(.cairo(12)).foregroundStyle(DW.tx2)
                    }.allowsHitTesting(false)
                }
            }
            .aspectRatio(16/9, contentMode: .fit)

            HStack(spacing: 10) {
                HStack(spacing: 4) { Circle().fill(Color.white).frame(width: 6, height: 6); Text("مباشر").font(.cairo(11, .bold)) }
                    .foregroundStyle(DW.tx).padding(.horizontal, 7).padding(.vertical, 2).background(DW.red, in: RoundedRectangle(cornerRadius: 6))
                Text(cur.map { name($0.ch) } ?? "اختر قناة").font(.cairo(15, .heavy)).foregroundStyle(DW.tx).lineLimit(1)
                if eng.onBackup && eng.ready {
                    Text("احتياط").font(.cairo(10.5, .bold)).foregroundStyle(DW.am).padding(.horizontal, 6).padding(.vertical, 1)
                        .overlay(Capsule().stroke(DW.am.opacity(0.6)))
                }
                Spacer(minLength: 0)
                Button { eng.toggleHD() } label: {
                    Text(eng.hd ? "HD" : "480p").font(.cairo(12.5, .heavy)).foregroundStyle(eng.hd ? DW.bg : DW.tx)
                        .padding(.horizontal, 9).frame(height: 30).background(eng.hd ? DW.am : DW.s2, in: Capsule())
                }
                Button { step(-1) } label: { Image(systemName: "chevron.right").frame(width: 38, height: 38).background(DW.s2, in: Circle()) }
                Button { step(1) } label: { Image(systemName: "chevron.left").frame(width: 38, height: 38).background(DW.s2, in: Circle()) }
            }
            .foregroundStyle(DW.tx).buttonStyle(.plain)
            .padding(.horizontal, 14).padding(.vertical, 8).background(DW.s1)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHeader(title: "القنوات الرياضيّة", count: list.count)
                    LazyVGrid(columns: cols, spacing: 12) {
                        ForEach(list) { c in tile(c) }
                    }.padding(.horizontal, 14)
                    Text("القنوات تتبدّل تلقائيًّا للاحتياط إذا الأصليّة وكفت.").font(.cairo(11.5)).foregroundStyle(DW.tx3)
                        .frame(maxWidth: .infinity).padding(.top, 16).padding(.bottom, 20)
                }
            }
        }
        .onAppear {
            if cur == nil { cur = list.first { $0.id == lastId } ?? list.first }
            if active, let c = cur { play(c) }
        }
        .onDisappear { eng.stop() }
        .sheet(isPresented: $showAcc) { NavigationStack { AccountView() }.environmentObject(store) }
        .onChange(of: acc.token) { _ in if acc.signedIn, let c = cur { showAcc = false; play(c) } }
        .onChange(of: active) { a in
            if a, let c = cur { play(c) } else if !a { eng.stop() }
        }
        .onChange(of: phase) { p in
            if p == .background { eng.stop() }
            else if p == .active, active, eng.player.currentItem == nil, let c = cur { play(c) }
        }
        .onReceive(refresh) { _ in if active { snapTick += 1 } }
    }

    private func tile(_ c: TVChannel) -> some View {
        let on = c.id == cur?.id
        return Button { pick(c) } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    DW.s2
                    Img(url: Api.img(c.ch.logo), mode: .fit).padding(18)
                    LinearGradient(colors: [Color.clear, Color.black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                }
                .aspectRatio(16/9, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 4) { Circle().fill(Color.white).frame(width: 5, height: 5); Text(on ? "يعرض الآن" : "مباشر").font(.cairo(10, .bold)) }
                        .foregroundStyle(DW.tx).padding(.horizontal, 6).padding(.vertical, 1)
                        .background(on ? DW.am : DW.red, in: RoundedRectangle(cornerRadius: 5)).padding(6)
                }
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? DW.am : Color(white: 1, opacity: 0.08), lineWidth: on ? 2 : 1))
                Text(name(c.ch)).font(.cairo(13.5, .bold)).foregroundStyle(on ? DW.am : Color.white).lineLimit(1)
            }
        }.buttonStyle(.plain)
    }
}

private struct LiveTV: View {
    let d: LiveData
    let active: Bool
    @StateObject private var eng = LiveEngine()
    @ObservedObject private var acc = Account.shared
    @EnvironmentObject private var store: Store
    @State private var showAcc = false
    @Environment(\.scenePhase) private var phase
    @AppStorage("dw_live_last") private var lastRaw = ""
    @State private var cur: Channel? = nil
    @State private var queue: [Channel] = []
    @State private var tab = 0
    @State private var gi = 0
    @State private var q = ""

    private func name(_ c: Channel) -> String { let n = Api.clean(c.name); return n.isEmpty ? c.name : n }
    private func norm(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "[أإآ]", with: "ا", options: .regularExpression)
            .replacingOccurrences(of: "ة", with: "ه").replacingOccurrences(of: "ى", with: "ي")
            .replacingOccurrences(of: "[\\u064B-\\u0652]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private func pick(_ c: Channel, _ list: [Channel]) {
        queue = list
        if c.id == cur?.id { if eng.failed { eng.play(c) }; return }
        cur = c; lastRaw = [c.id, c.name, c.logo].joined(separator: "\u{1F}")
        if active { eng.play(c) }
    }
    private func step(_ dir: Int) {
        guard !queue.isEmpty else { return }
        let i = queue.firstIndex { $0.id == cur?.id } ?? -dir
        pick(queue[((i + dir) % queue.count + queue.count) % queue.count], queue)
    }

    var body: some View {
        VStack(spacing: 0) {
            // ═══ الشاشة ═══
            ZStack {
                Color.black
                PlayerBox(player: eng.player)
                if eng.needLogin {
                    VStack(spacing: 10) {
                        Text("البثّ المباشر للمسجّلين بدورلي").font(.cairo(15, .bold)).foregroundStyle(DW.tx)
                        Text("سجّل دخولك أو سوّي حساب مجّاني بثواني").font(.cairo(12)).foregroundStyle(DW.tx2)
                        ChipView(title: "سجّل دخول أو سوّي حساب", on: true) { showAcc = true }
                    }.padding().background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                } else if eng.failed {
                    VStack(spacing: 10) {
                        Text("هذي القناة ما تشتغل هسه").font(.cairo(15, .bold)).foregroundStyle(DW.tx)
                        HStack(spacing: 8) {
                            ChipView(title: "إعادة المحاولة", on: false) { if let c = cur { eng.play(c) } }
                            ChipView(title: "القناة التالية", on: true) { step(1) }
                        }
                    }.padding().background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                } else if !eng.ready && cur != nil {
                    VStack(spacing: 8) {
                        ProgressView().tint(DW.am).scaleEffect(1.3)
                        Text("جارِ فتح القناة… البثّ المباشر ياخذ ثواني").font(.cairo(12)).foregroundStyle(DW.tx2)
                    }.allowsHitTesting(false)
                }
            }
            .aspectRatio(16/9, contentMode: .fit)

            // شريط القناة الحاليّة
            HStack(spacing: 10) {
                HStack(spacing: 4) { Circle().fill(.white).frame(width: 6, height: 6); Text("مباشر").font(.cairo(11, .bold)) }
                    .foregroundStyle(DW.tx).padding(.horizontal, 7).padding(.vertical, 2).background(DW.red, in: RoundedRectangle(cornerRadius: 6))
                Text(cur.map(name) ?? "اختر قناة").font(.cairo(15, .heavy)).foregroundStyle(DW.tx).lineLimit(1)
                Spacer(minLength: 0)
                Button { eng.toggleHD() } label: {
                    Text(eng.hd ? "HD" : "480p").font(.cairo(12.5, .heavy)).foregroundStyle(eng.hd ? DW.bg : DW.tx)
                        .padding(.horizontal, 9).frame(height: 30).background(eng.hd ? DW.am : DW.s2, in: Capsule())
                }
                Button { step(-1) } label: { Image(systemName: "chevron.right").frame(width: 38, height: 38).background(DW.s2, in: Circle()) }
                Button { step(1) } label: { Image(systemName: "chevron.left").frame(width: 38, height: 38).background(DW.s2, in: Circle()) }
            }
            .foregroundStyle(DW.tx).buttonStyle(.plain)
            .padding(.horizontal, 14).padding(.vertical, 8).background(DW.s1)

            guide
        }
        .onAppear {
            if cur == nil {
                let p = lastRaw.split(separator: "\u{1F}", omittingEmptySubsequences: false).map(String.init)
                let first = p.count == 3 && !p[0].isEmpty ? Channel(id: p[0], name: p[1], logo: p[2])
                    : (d.picks.first?.channels.first ?? d.ar.first?.channels.first)
                if d.picks.isEmpty { tab = 1 }
                if let f = first {
                    queue = (d.picks + d.ar + d.fr).first { $0.channels.contains { $0.id == f.id } }?.channels ?? []
                    cur = f
                }
            }
            if active, let c = cur { eng.play(c) }
        }
        .onDisappear { eng.stop() }
        // نطلع من تبويب المباشر ⇒ نوقف البثّ فورًا؛ نرجع ⇒ نكمّل نفس القناة
        .sheet(isPresented: $showAcc) { NavigationStack { AccountView() }.environmentObject(store) }
        .onChange(of: acc.token) { _ in if acc.signedIn, let c = cur { showAcc = false; eng.play(c) } }
        .onChange(of: active) { a in
            if a, let c = cur { eng.play(c) } else if !a { eng.stop() }
        }
        .onChange(of: phase) { p in
            if p == .background { eng.stop() }
            else if p == .active, active, eng.player.currentItem == nil, let c = cur { eng.play(c) }
        }
    }

    // ═══ الدليل ═══
    private var guide: some View {
        let qn = norm(q)
        let groups = tab == 2 ? d.fr : d.ar
        let g = groups.indices.contains(gi) ? groups[gi] : groups.first
        var seen = Set<String>()
        let found: [Channel] = qn.count < 2 ? [] : Array((d.picks + d.ar + d.fr).flatMap(\.channels)
            .filter { seen.insert($0.id).inserted && norm(name($0)).contains(qn) }.prefix(200))
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if !d.picks.isEmpty { ChipView(title: "مختارة", on: tab == 0 && qn.count < 2) { q = ""; tab = 0 } }
                        ChipView(title: "عربي  \(d.ar.reduce(0) { $0 + $1.channels.count })", on: tab == 1 && qn.count < 2) { q = ""; tab = 1; gi = 0 }
                        ChipView(title: "أجنبي  \(d.fr.reduce(0) { $0 + $1.channels.count })", on: tab == 2 && qn.count < 2) { q = ""; tab = 2; gi = 0 }
                    }.padding(.horizontal, 16)
                }.padding(.top, 12)
                TextField("", text: $q, prompt: Text("دوّر على قناة… (MBC، بي إن، الجزيرة)").foregroundColor(DW.tx3))
                    .font(.cairo(14)).foregroundStyle(DW.tx).padding(.horizontal, 14).padding(.vertical, 11)
                    .background(DW.s2, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 16).padding(.vertical, 10)
                    .autocorrectionDisabled()

                if qn.count >= 2 {
                    if found.isEmpty { Text("ما لكينا قناة بهذا الاسم").font(.cairo(14)).foregroundStyle(DW.tx3).padding(24) }
                    ForEach(found) { c in row(c) { pick(c, found) } }
                } else if tab == 0 {
                    ForEach(Array(d.picks.enumerated()), id: \.offset) { _, pg in
                        SectionHeader(title: "\(pg.title)  ·  \(pg.channels.count)")
                        ForEach(pg.channels) { c in row(c) { pick(c, pg.channels) } }
                    }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(groups.enumerated()), id: \.offset) { i, gr in
                                ChipView(title: "\(gr.title)  \(gr.channels.count)", on: gr.title == g?.title) { gi = i }
                            }
                        }.padding(.horizontal, 16)
                    }.padding(.bottom, 8)
                    if let g { ForEach(g.channels) { c in row(c) { pick(c, g.channels) } } }
                }
                Spacer(minLength: 20)
            }
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private func row(_ c: Channel, _ tap: @escaping () -> Void) -> some View {
        let on = c.id == cur?.id
        return Button(action: tap) {
            HStack(spacing: 12) {
                Img(url: Api.img(c.logo), mode: .fit).padding(5).frame(width: 74, height: 44).background(DW.s2, in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(name(c)).font(.cairo(14, .bold)).foregroundStyle(on ? DW.am : .white).lineLimit(1)
                    if on { Text("يعرض الآن").font(.cairo(11)).foregroundStyle(DW.am.opacity(0.8)) }
                }
                Spacer(minLength: 0)
                if on { Circle().fill(DW.red).frame(width: 8, height: 8) }
            }
            .padding(8)
            .background(on ? DW.am.opacity(0.14) : DW.s1, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? DW.am.opacity(0.6) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).padding(.horizontal, 12).padding(.vertical, 3)
    }

    private func snapCard(_ c: Channel) -> some View {
        let on = c.id == cur?.id
        return Button { pick(c, d.onAir) } label: {
            VStack(alignment: .leading, spacing: 5) {
                Color.clear.frame(width: 190).aspectRatio(16/9, contentMode: .fit)
                    .overlay(Img(url: Api.snap(c.id)))
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 4) { Circle().fill(.white).frame(width: 5, height: 5); Text("مباشر").font(.cairo(10, .bold)) }
                            .foregroundStyle(DW.tx).padding(.horizontal, 6).padding(.vertical, 1).background(DW.red, in: RoundedRectangle(cornerRadius: 5)).padding(6)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? DW.am : .clear, lineWidth: 2))
                Text(c.name).font(.cairo(13, .bold)).foregroundStyle(on ? DW.am : .white).lineLimit(1)
            }
        }.buttonStyle(.plain)
    }
}
