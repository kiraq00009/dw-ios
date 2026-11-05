import AVKit
import UIKit

/// عنصر قابل للتشغيل (فيلم أو حلقة)
struct Media {
    var kind: String; var id: String; var ext: String; var title: String
    var card: Item; var label: String = ""; var season: Int? = nil; var episode: Int? = nil; var startAt: Double = 0
}

/// التشغيل بمشغّل آبل نفسه (ملء الشاشة، AirPlay، صورة داخل صورة، شاشة القفل).
/// المصادر كلّها عبر سيرفرنا: mp4 ⇒ /vod · نسخة جاهزة ⇒ /vodx · غيره ⇒ /hlsvod (تحويل السيرفر، نفس سفاري) · مباشر ⇒ /hls
@MainActor
enum Player {
    static func movie(_ it: Item) {
        let r = Store.shared.pos("movie", it.id)
        let start = (r.map { $0.t / max(1, $0.d) < 0.92 ? $0.t : 0 }) ?? 0
        present(PlayerVC(queue: [Media(kind: "movie", id: it.id, ext: it.ext, title: it.title, card: it, startAt: start)], index: 0))
    }
    static func episodes(_ show: Item, _ eps: [Ep], _ index: Int) {
        let q = eps.map { e -> Media in
            let r = Store.shared.pos("series", e.id)
            return Media(kind: "series", id: e.id, ext: e.ext, title: show.title, card: show, label: "م\(e.season) ح\(e.num)",
                         season: e.season, episode: e.num, startAt: (r.map { $0.t / max(1, $0.d) < 0.92 ? $0.t : 0 }) ?? 0)
        }
        present(PlayerVC(queue: q, index: index))
    }
    static func resume(_ r: ResumeRec) {
        if r.card.isSeries {
            Task { @MainActor in
                guard let s = try? await Api.series(r.card.id), let i = s.eps.firstIndex(where: { $0.id == r.id }) else { return }
                episodes(r.card, s.eps, i)
            }
        } else { movie(r.card) }
    }
    static func live(_ ch: Channel) { present(PlayerVC(live: ch)) }

    static func present(_ vc: UIViewController) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
        var top = root; while let p = top.presentedViewController { top = p }
        vc.modalPresentationStyle = .fullScreen
        top.present(vc, animated: true)
    }
}

final class PlayerVC: AVPlayerViewController {
    private var queue: [Media] = []; private var index = 0; private var liveCh: Channel?
    private var timeObs: Any?; private var endObs: NSObjectProtocol?; private var statusObs: NSKeyValueObservation?
    private var cues: [(s: Double, e: Double, t: String)] = []
    private let subLabel = UILabel(), msgLabel = UILabel()
    private var gen = 0, attempts = 0, lastSave = 0.0

    convenience init(queue: [Media], index: Int) { self.init(); self.queue = queue; self.index = index }
    convenience init(live: Channel) { self.init(); self.liveCh = live }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        allowsPictureInPicturePlayback = true
        player = AVPlayer()
        let ov = contentOverlayView ?? view!
        for l in [subLabel, msgLabel] { l.translatesAutoresizingMaskIntoConstraints = false; l.numberOfLines = 0; l.textAlignment = .center; ov.addSubview(l) }
        subLabel.font = UIFont(name: "Cairo-Bold", size: 22) ?? .boldSystemFont(ofSize: 22)
        subLabel.textColor = .white
        subLabel.layer.shadowColor = UIColor.black.cgColor; subLabel.layer.shadowRadius = 3; subLabel.layer.shadowOpacity = 1; subLabel.layer.shadowOffset = .zero
        msgLabel.font = UIFont(name: "Cairo-Bold", size: 17) ?? .boldSystemFont(ofSize: 17)
        msgLabel.textColor = UIColor.white.withAlphaComponent(0.85)
        NSLayoutConstraint.activate([
            subLabel.leadingAnchor.constraint(equalTo: ov.leadingAnchor, constant: 40), subLabel.trailingAnchor.constraint(equalTo: ov.trailingAnchor, constant: -40),
            subLabel.bottomAnchor.constraint(equalTo: ov.safeAreaLayoutGuide.bottomAnchor, constant: -28),
            msgLabel.centerXAnchor.constraint(equalTo: ov.centerXAnchor), msgLabel.centerYAnchor.constraint(equalTo: ov.centerYAnchor, constant: 60),
            msgLabel.widthAnchor.constraint(lessThanOrEqualTo: ov.widthAnchor, constant: -40)])
        timeObs = player?.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.4, preferredTimescale: 600), queue: .main) { [weak self] t in self?.tick(t.seconds) }
        start()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // pause وحده يخلّي AVPlayer يكمّل تحميل بالخلفيّة ⇒ يمسك خطّ المزوّد والفيلم الجاي يلكاه «مشغول» (٢٥ث انتظار).
        // فنفرّغ المشغّل كلّش ونلغي أيّ إعادة محاولة معلّقة.
        if isBeingDismissed { save(force: true); gen += 1; player?.pause(); player?.replaceCurrentItem(with: nil) }
    }
    deinit {
        if let o = timeObs { player?.removeTimeObserver(o) }
        if let e = endObs { NotificationCenter.default.removeObserver(e) }
    }

    private var cur: Media? { queue.indices.contains(index) ? queue[index] : nil }

    private func start() {
        gen += 1; let my = gen; attempts = 0; cues = []; subLabel.text = nil
        if let ch = liveCh {
            setSource(URL(string: Cfg.base + "/hls?stream_id=" + Api.enc(ch.id)), my: my, msg: "جارِ فتح القناة…")
            return
        }
        guard let m = cur else { return }
        let q = "kind=\(m.kind)&id=\(Api.enc(m.id))&ext=\(Api.enc(m.ext.lowercased()))"
        // الترجمة تتحمّل بالتوازي — كانت تأخّر بداية الفيلم لحدّ ما تنزل
        Task { @MainActor in await loadSubs(m, my) }
        Task { @MainActor in
            if m.ext.lowercased() == "mp4" { setSource(URL(string: Cfg.base + "/vod?" + q), my: my, start: m.startAt); return }
            // نسخة mp4 كاملة جاهزة بقرصنا؟ (فحص لحظيّ ما يطلق تحويل)
            var req = URLRequest(url: URL(string: Cfg.base + "/vodx?" + q + "&probe=1")!); req.setValue("bytes=0-0", forHTTPHeaderField: "Range"); req.timeoutInterval = 8
            let ok = ((try? await Api.session.data(for: req))?.1 as? HTTPURLResponse).map { $0.statusCode == 206 || $0.statusCode == 200 } ?? false
            guard my == gen else { return }
            // المزوّد يكتب «mkv» لأعمال كثيرة وهو يخدمها mp4 بس ⇒ المصدر يردّ 422 «dead source».
            // فحص لحظيّ: إذا الامتداد المكتوب ميّت نشغّل نسخة mp4 مباشرة (AVPlayer يشغّلها بلا تحويل).
            if !ok {
                var rq = URLRequest(url: URL(string: Cfg.base + "/raw?" + q)!); rq.setValue("bytes=0-1", forHTTPHeaderField: "Range"); rq.timeoutInterval = 12
                let code = ((try? await Api.session.data(for: rq))?.1 as? HTTPURLResponse)?.statusCode ?? 0
                guard my == gen else { return }
                if code == 422 {
                    let q2 = "kind=\(m.kind)&id=\(Api.enc(m.id))&ext=mp4"
                    setSource(URL(string: Cfg.base + "/vod?" + q2), my: my, start: m.startAt); return
                }
                if code == 503 { msgLabel.text = "الخطّ مشغول هسه (مشاهدين هواية) — جرّب بعد دقيقة"; return }
            }
            let key = "\(m.kind)_\(m.id)_\(m.ext.lowercased())"
            // HEVC: السيرفر ما يحوّله للآيفون/المتصفّح (415 codec_unsupported) — كان المشغّل يعيد المحاولة ٣٠ مرّة بلا فائدة.
            // ندوّر نسخة ثانية من نفس العمل تشتغل (بالعادة نسخة عربيّة mp4) ونشغّل نفس الحلقة منها.
            if !ok, let hu = URL(string: Cfg.base + "/hlsvod/" + key + "/master.m3u8"),
               let r = try? await Api.session.data(from: hu), (r.1 as? HTTPURLResponse)?.statusCode == 415 {
                guard my == gen else { return }
                msgLabel.text = "هذي النسخة ما تشتغل على الآيفون — ندوّر نسخة ثانية…"
                if let alt = await alternative(for: m), my == gen {
                    queue[index] = alt; start(); return
                }
                guard my == gen else { return }
                msgLabel.text = "هذي النسخة ترميزها HEVC وما تشتغل على الآيفون 😕\nابحث عن نفس العمل، بالعادة أكو نسخة عربيّة تشتغل"
                return
            }
            setSource(URL(string: ok ? Cfg.base + "/vodx?" + q : Cfg.base + "/hlsvod/" + key + "/master.m3u8"), my: my, start: m.startAt,
                      msg: ok ? "جارِ التشغيل…" : "نجهّز العمل للآيفون — ثواني…")
        }
    }

    private func setSource(_ url: URL?, my: Int, start: Double = 0, msg: String = "جارِ التشغيل…") {
        guard let url, my == gen else { return }
        msgLabel.text = msg
        let item = AVPlayerItem(url: url)
        statusObs = item.observe(\.status) { [weak self] it, _ in
            DispatchQueue.main.async {
                guard let self, my == self.gen else { return }
                if it.status == .readyToPlay { self.msgLabel.text = nil; if start > 5 { self.player?.seek(to: CMTime(seconds: start, preferredTimescale: 600)) }; self.player?.play() }
                else if it.status == .failed { self.retry(url, my: my, start: start) }
            }
        }
        if let e = endObs { NotificationCenter.default.removeObserver(e) }
        endObs = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in self?.ended() }
        player?.replaceCurrentItem(with: item)
        player?.play()
    }

    /// تحويل السيرفر يحتاج ثواني بأوّل مرّة ⇒ نعيد المحاولة بهدوء بدل ما نفشل
    private func retry(_ url: URL, my: Int, start: Double) {
        attempts += 1
        if attempts > 30 { msgLabel.text = "تعذّر التشغيل 😕\nارجع وجرّب بعد شوي"; return }
        // /vod و/vodx يفشلون بس إذا الخطّ مشغول (٥٠٣ بعد ٢٥ث انتظار) — نكول هذا بصراحة؛ /hlsvod = تحويل أوّل مرّة
        let busy = !url.path.hasPrefix("/hlsvod")
        msgLabel.text = busy ? "الخطّ مشغول هسه (مشاهدين هواية)\nنحاول مرّة ثانية تلقائيًّا… (\(attempts))"
                             : (attempts > 3 ? "نجهّز العمل لأوّل مرّة — لحظات…" : "جارِ التشغيل…")
        if busy && attempts > 8 { msgLabel.text = "الخطّ مشغول هسه 😕\nارجع وجرّب بعد دقايق"; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in if my == self?.gen { self?.setSource(url, my: my, start: start, msg: self?.msgLabel.text ?? "") } }
    }

    /// نسخة ثانية لنفس العمل (نفس الاسم والنوع) صيغتها mp4 — للمسلسل: نفس الموسم والحلقة
    private func alternative(for m: Media) async -> Media? {
        func norm(_ n: String) -> String {
            Api.clean(n).lowercased()
                .replacingOccurrences(of: "\\[[^\\]]*\\]", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\(?(19|20)\\d{2}\\)?", with: "", options: .regularExpression)
                .replacingOccurrences(of: "[^\\p{L}\\p{N}]+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        let t = norm(m.card.name)
        guard !t.isEmpty, let res = try? await Api.search(m.card.title) else { return nil }
        let cands = res.filter { $0.kind == m.card.kind && $0.id != m.card.id && norm($0.name) == t }
        for c in cands.prefix(4) {
            if !m.card.isSeries {
                if c.ext.lowercased() == "mp4" { return Media(kind: "movie", id: c.id, ext: "mp4", title: c.title, card: c) }
                continue
            }
            guard let s = try? await Api.series(c.id),
                  let e = s.eps.first(where: { $0.season == (m.season ?? 1) && $0.num == (m.episode ?? 1) }),
                  e.ext.lowercased() == "mp4" else { continue }
            return Media(kind: "series", id: e.id, ext: e.ext, title: c.title, card: c, label: m.label, season: e.season, episode: e.num)
        }
        return nil
    }

    private func ended() {
        save(force: true, ended: true)
        if liveCh == nil, index + 1 < queue.count { index += 1; queue[index].startAt = 0; start() }
        else { dismiss(animated: true) }
    }

    private func tick(_ t: Double) {
        if !cues.isEmpty {
            let hit = cues.last { $0.s <= t && $0.e >= t }
            if subLabel.text != hit?.t { subLabel.text = hit?.t }
        }
        if t - lastSave > 10 || t < lastSave { lastSave = t; save() }
    }

    private func save(force: Bool = false, ended: Bool = false) {
        guard liveCh == nil, let m = cur, let p = player, let it = p.currentItem else { return }
        let d = it.duration.seconds; var t = p.currentTime().seconds
        guard d.isFinite, d > 0, t.isFinite else { return }
        if ended { t = d }
        if t < 5 && !force { return }
        Store.shared.save(ResumeRec(kind: m.kind, id: m.id, ext: m.ext, t: t, d: d, at: Date().timeIntervalSince1970, card: m.card, label: m.label))
    }

    /// الترجمة العربيّة (نفس مصدر الموقع) — نرسمها بنفسنا بخطّ كبير
    private func loadSubs(_ m: Media, _ my: Int) async {
        let r = await Api.subtitles(kind: m.kind, id: m.id, title: m.title, season: m.season, episode: m.episode)
        guard !r.hard, let s = r.url, let u = URL(string: s), let res = try? await Api.session.data(from: u), my == gen else { return }
        cues = PlayerVC.parse(String(decoding: res.0, as: UTF8.self))
    }
    static func parse(_ txt: String) -> [(s: Double, e: Double, t: String)] {
        func ts(_ s: Substring) -> Double? {
            let p = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".").split(separator: ":").map { Double($0) ?? .nan }
            if p.count == 3 { return p[0] * 3600 + p[1] * 60 + p[2] }; if p.count == 2 { return p[0] * 60 + p[1] }; return nil
        }
        var out: [(s: Double, e: Double, t: String)] = []
        for block in txt.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n\n") {
            let lines = block.split(separator: "\n", omittingEmptySubsequences: false)
            guard let li = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let ab = lines[li].components(separatedBy: "-->")
            guard ab.count == 2, let s = ts(Substring(ab[0])), let e = ts(Substring(ab[1].split(separator: " ").first ?? "")), s.isFinite, e.isFinite else { continue }
            let t = lines[(li + 1)...].joined(separator: "\n").replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { out.append((s, e, t)) }
        }
        return out.sorted { $0.s < $1.s }
    }
}
