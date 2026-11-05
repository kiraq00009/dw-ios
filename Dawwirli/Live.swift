import SwiftUI
import AVKit

/// ═══ البثّ المباشر — «تلفزيون داخل التطبيق» ═══
/// نفس قسم التلفزيون بالموقع وتطبيق الأندرويد: شاشة تشغّل القناة بمكانها فوق + دليل تحتها
/// (مختارة بلقطات حيّة / عربي / أجنبي + بحث)، ويتذكّر آخر قناة.
/// مشغّل واحد بس عبر /hls بسيرفرنا، ويوقف لمّا تطلع من القسم.
struct LiveData { var ar: [LiveGroup]; var fr: [LiveGroup]; var picks: [LiveGroup]; var onAir: [Channel] }

struct LiveView: View {
    /// true بس لمّا تبويب «مباشر» هو الظاهر — قبلها ما نشغّل ولا نفتح اتّصال
    var active = true
    var body: some View {
        Loader(load: {
            async let all = Api.live()
            async let p = Api.livePicks()
            async let b = Api.liveBanner()
            let (ar, fr) = try await all
            return LiveData(ar: ar, fr: fr, picks: await p, onAir: await b)
        }) { d in LiveTV(d: d, active: active) }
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
    private var obs: NSKeyValueObservation?
    private var gen = 0

    func play(_ ch: Channel) {
        gen += 1; let my = gen
        failed = false; ready = false
        // بدونها الصوت ينكتم إذا زرّ الصامت مفعّل بالآيفون
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        // قناة عالقة بلا خطأ (المزوّد ما يردّ) ⇒ بعد ٢٥ث نعرض «ما تشتغل» بدل دوّامة للأبد
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in
            guard let self, my == self.gen, !self.ready else { return }
            self.failed = true; self.player.pause()
        }
        guard let u = URL(string: Cfg.base + "/hls?stream_id=" + Api.enc(ch.id)) else { return }
        let item = AVPlayerItem(url: u)
        obs = item.observe(\.status) { [weak self] it, _ in
            Task { @MainActor in
                guard let self, my == self.gen else { return }
                if it.status == .readyToPlay { self.ready = true; self.player.play() }
                else if it.status == .failed { self.failed = true }
            }
        }
        player.replaceCurrentItem(with: item)
        player.play()
    }
    func stop() { gen += 1; obs = nil; player.pause(); player.replaceCurrentItem(with: nil) }
}

private struct LiveTV: View {
    let d: LiveData
    let active: Bool
    @StateObject private var eng = LiveEngine()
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
                if eng.failed {
                    VStack(spacing: 10) {
                        Text("هذي القناة ما تشتغل هسه").font(.cairo(15, .bold)).foregroundStyle(.white)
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
                    .foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2).background(DW.red, in: RoundedRectangle(cornerRadius: 6))
                Text(cur.map(name) ?? "اختر قناة").font(.cairo(15, .heavy)).foregroundStyle(.white).lineLimit(1)
                Spacer(minLength: 0)
                Button { step(-1) } label: { Image(systemName: "chevron.right").frame(width: 38, height: 38).background(DW.s2, in: Circle()) }
                Button { step(1) } label: { Image(systemName: "chevron.left").frame(width: 38, height: 38).background(DW.s2, in: Circle()) }
            }
            .foregroundStyle(.white).buttonStyle(.plain)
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
                    .font(.cairo(14)).foregroundStyle(.white).padding(.horizontal, 14).padding(.vertical, 11)
                    .background(DW.s2, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 16).padding(.vertical, 10)
                    .autocorrectionDisabled()

                if qn.count >= 2 {
                    if found.isEmpty { Text("ما لكينا قناة بهذا الاسم").font(.cairo(14)).foregroundStyle(DW.tx3).padding(24) }
                    ForEach(found) { c in row(c) { pick(c, found) } }
                } else if tab == 0 {
                    if !d.onAir.isEmpty {
                        SectionHeader(title: "على الهواء الآن")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) { ForEach(d.onAir) { c in snapCard(c) } }.padding(.horizontal, 16)
                        }
                    }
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
                            .foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 1).background(DW.red, in: RoundedRectangle(cornerRadius: 5)).padding(6)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? DW.am : .clear, lineWidth: 2))
                Text(c.name).font(.cairo(13, .bold)).foregroundStyle(on ? DW.am : .white).lineLimit(1)
            }
        }.buttonStyle(.plain)
    }
}
