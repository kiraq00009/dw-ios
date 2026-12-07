import AVKit
import UIKit

/// عنصر قابل للتشغيل (فيلم أو حلقة)
struct Media {
    var kind: String; var id: String; var ext: String; var title: String
    var card: Item; var label: String = ""; var season: Int? = nil; var episode: Int? = nil; var startAt: Double = 0
    /// ملفّ منزَّل على الجهاز — يشتغل بلا نت
    var local: URL? = nil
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
    /// تشغيل نسخة منزَّلة (بلا نت)
    static func offline(_ r: DLRec) {
        let p = Store.shared.pos(r.kind, r.mid)
        let start = (p.map { $0.t / max(1, $0.d) < 0.92 ? $0.t : 0 }) ?? 0
        present(PlayerVC(queue: [Media(kind: r.kind, id: r.mid, ext: r.ext, title: r.title, card: r.card, label: r.label,
                                       season: r.season, episode: r.episode, startAt: start, local: DL.file(r.key))], index: 0))
    }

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
    private let subBtn = UIButton(type: .system)
    private let nextBtn = UIButton(type: .system)
    private var subTracks: [(label: String, url: String)] = []
    private var subSel = -1
    private var subHard = false
    private var subLoading = false
    private var subOff = 0.0
    private var gen = 0, attempts = 0, lastSave = 0.0
    private var tsTried = false
    /// المصدر الحاليّ جاي من طريق محفوظ (بلا فحص) — إذا فشل نرجع للفحوص
    private var routed = false

    convenience init(queue: [Media], index: Int) { self.init(); self.queue = queue; self.index = index }
    convenience init(live: Channel) { self.init(); self.liveCh = live }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        allowsPictureInPicturePlayback = true
        player = AVPlayer()
        let ov = contentOverlayView ?? view!
        for l in [subLabel, msgLabel] { l.translatesAutoresizingMaskIntoConstraints = false; l.numberOfLines = 0; l.textAlignment = .center; ov.addSubview(l) }
        let subPt: CGFloat = [17, 22, 28][max(0, min(2, Prefs.subSize))]
        subLabel.font = DWFont.ui(subPt)
        subLabel.textColor = .white
        subLabel.layer.shadowColor = UIColor.black.cgColor; subLabel.layer.shadowRadius = 3; subLabel.layer.shadowOpacity = 1; subLabel.layer.shadowOffset = .zero
        msgLabel.font = DWFont.ui(17)
        msgLabel.textColor = UIColor.white.withAlphaComponent(0.85)
        NSLayoutConstraint.activate([
            subLabel.leadingAnchor.constraint(equalTo: ov.leadingAnchor, constant: 40), subLabel.trailingAnchor.constraint(equalTo: ov.trailingAnchor, constant: -40),
            subLabel.bottomAnchor.constraint(equalTo: ov.safeAreaLayoutGuide.bottomAnchor, constant: -28),
            msgLabel.centerXAnchor.constraint(equalTo: ov.centerXAnchor), msgLabel.centerYAnchor.constraint(equalTo: ov.centerYAnchor, constant: 60),
            msgLabel.widthAnchor.constraint(lessThanOrEqualTo: ov.widthAnchor, constant: -40)])
        // زرّ الترجمة: اختيار المسار / إطفاء / تقديم وتأخير — يبقى ظاهر فوق المشغّل
        if liveCh == nil {
            var cfg = UIButton.Configuration.filled()
            cfg.image = UIImage(systemName: "captions.bubble.fill"); cfg.baseForegroundColor = .white
            cfg.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45); cfg.cornerStyle = .capsule
            cfg.contentInsets = NSDirectionalEdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12)
            subBtn.configuration = cfg
            subBtn.showsMenuAsPrimaryAction = true
            subBtn.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subBtn)
            NSLayoutConstraint.activate([
                subBtn.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -14),
                subBtn.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 58)])
            buildSubMenu()
            // زرّ «الحلقة التالية» — يظهر بالمسلسلات فقط
            var nc = UIButton.Configuration.filled()
            nc.image = UIImage(systemName: "forward.end.fill"); nc.title = "التالية"; nc.imagePadding = 6
            nc.baseForegroundColor = .white; nc.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45); nc.cornerStyle = .capsule
            nc.contentInsets = NSDirectionalEdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12)
            nextBtn.configuration = nc
            nextBtn.translatesAutoresizingMaskIntoConstraints = false
            nextBtn.addAction(UIAction { [weak self] _ in self?.goNext() }, for: .touchUpInside)
            view.addSubview(nextBtn)
            NSLayoutConstraint.activate([
                nextBtn.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -14),
                nextBtn.topAnchor.constraint(equalTo: subBtn.bottomAnchor, constant: 10)])
            nextBtn.isHidden = true
        }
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
        gen += 1; let my = gen; attempts = 0; tsTried = false; cues = []; subLabel.text = nil; subTracks = []; subSel = -1; subOff = 0; subHard = false
        if let ch = liveCh {
            if !Account.shared.signedIn { msgLabel.text = "البثّ المباشر للمسجّلين — سجّل دخولك من «حسابي»"; return }
            setSource(Account.shared.liveURL(ch.id), my: my, msg: "جارِ فتح القناة…")
            return
        }
        guard let m = cur else { return }
        nextBtn.isHidden = !(m.kind == "series" && index + 1 < queue.count)
        // نسخة منزَّلة: تشتغل من الجهاز مباشرة، وترجمتها المحفوظة ويّاها
        if let f = m.local {
            let sub = DL.sub(DL.key(m.kind, m.id, m.ext))
            if FileManager.default.fileExists(atPath: sub.path) {
                subTracks = [(label: "عربي (محفوظة)", url: sub.absoluteString)]; buildSubMenu()
                if Prefs.subOn { Task { @MainActor in await self.selectSub(0, my: my, remember: false) } }
            } else { buildSubMenu() }
            setSource(f, my: my, start: m.startAt)
            return
        }
        let q = "kind=\(m.kind)&id=\(Api.enc(m.id))&ext=\(Api.enc(m.ext.lowercased()))"
        // الترجمة تتحمّل بالتوازي — كانت تأخّر بداية الفيلم لحدّ ما تنزل
        Task { @MainActor in await loadSubs(m, my) }
        Task { @MainActor in
            let key = "\(m.kind)_\(m.id)_\(m.ext.lowercased())"
            let q2 = "kind=\(m.kind)&id=\(Api.enc(m.id))&ext=mp4"
            routed = false
            // الحلقة الجاية نجهّزها من هسه حتى تفتح فورًا
            if m.kind == "series", index + 1 < queue.count { Api.prewarm([queue[index + 1]], series: m.card.id) }
            if m.ext.lowercased() == "mp4" { setSource(URL(string: Cfg.base + "/vod?" + q), my: my, start: m.startAt); return }
            // طريق هذا العمل نعرفه من مرّة سابقة ⇒ يشتغل فورًا بلا فحوص
            if Route.get(key) == "m" { routed = true; setSource(URL(string: Cfg.base + "/vod?" + q2), my: my, start: m.startAt); return }
            // نسخة mp4 كاملة جاهزة بقرصنا؟ (فحص لحظيّ ما يطلق تحويل)
            let c1 = await Self.code(Cfg.base + "/vodx?" + q + "&probe=1", range: "bytes=0-0", timeout: 8)
            guard my == gen else { return }
            if c1 == 206 || c1 == 200 { setSource(URL(string: Cfg.base + "/vodx?" + q), my: my, start: m.startAt); return }
            // المزوّد يكتب «mkv» لأعمال كثيرة وهو يخدمها mp4 بس ⇒ المصدر يردّ 422 «dead source».
            // فحص لحظيّ: إذا الامتداد المكتوب ميّت نشغّل نسخة mp4 مباشرة (AVPlayer يشغّلها بلا تحويل).
            let code = await Self.code(Cfg.base + "/raw?" + q, range: "bytes=0-1", timeout: 12)
            guard my == gen else { return }
            if code == 422 { Route.set(key, "m"); setSource(URL(string: Cfg.base + "/vod?" + q2), my: my, start: m.startAt); return }
            if code == 503 { msgLabel.text = "الخطّ مشغول هسه (مشاهدين هواية) — جرّب بعد دقيقة"; return }
            // HEVC: السيرفر ما يحوّله للآيفون/المتصفّح (415 codec_unsupported) — كان المشغّل يعيد المحاولة ٣٠ مرّة بلا فائدة.
            // ندوّر نسخة ثانية من نفس العمل تشتغل (بالعادة نسخة عربيّة mp4) ونشغّل نفس الحلقة منها.
            let hls = Cfg.base + "/hlsvod/" + key + "/master.m3u8"
            if await Self.code(hls, range: nil, timeout: 20) == 415 {
                guard my == gen else { return }
                msgLabel.text = "هذي النسخة ما تشتغل على الآيفون — ندوّر نسخة ثانية…"
                if let alt = await alternative(for: m), my == gen {
                    queue[index] = alt; start(); return
                }
                guard my == gen else { return }
                msgLabel.text = "هذي النسخة ترميزها HEVC وما تشتغل على الآيفون 😕\nابحث عن نفس العمل، بالعادة أكو نسخة عربيّة تشتغل"
                return
            }
            setSource(URL(string: hls), my: my, start: m.startAt, msg: "نجهّز العمل للآيفون — ثواني…")
        }
    }

    private static func code(_ url: String, range: String?, timeout: TimeInterval) async -> Int {
        guard let u = URL(string: url) else { return 0 }
        var r = URLRequest(url: u); r.timeoutInterval = timeout
        if let range { r.setValue(range, forHTTPHeaderField: "Range") }
        return ((try? await Api.session.data(for: r))?.1 as? HTTPURLResponse)?.statusCode ?? 0
    }

    private func setSource(_ url: URL?, my: Int, start: Double = 0, msg: String = "جارِ التشغيل…") {
        guard let url, my == gen else { return }
        msgLabel.text = msg
        let item = AVPlayerItem(url: url)
        // اسم العمل على شاشة القفل ومركز التحكّم وAirPlay
        let md = AVMutableMetadataItem()
        md.identifier = .commonIdentifierTitle
        md.value = ((liveCh?.name ?? cur.map { $0.label.isEmpty ? $0.title : $0.title + " — " + $0.label }) ?? "Dawwirli") as NSString
        md.extendedLanguageTag = "und"
        item.externalMetadata = [md]
        statusObs = item.observe(\.status) { [weak self] it, _ in
            DispatchQueue.main.async {
                guard let self, my == self.gen else { return }
                if it.status == .readyToPlay { self.msgLabel.text = nil; if start > 5 { self.player?.seek(to: CMTime(seconds: start, preferredTimescale: 600)) }
                    if self.liveCh == nil { self.player?.playImmediately(atRate: 1) } else { self.player?.play() } }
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
        if routed, let m = cur { routed = false; Route.clear("\(m.kind)_\(m.id)_\(m.ext.lowercased())"); self.start(); return }
        if url.isFileURL { msgLabel.text = "الملفّ المنزَّل ما يشتغل 😕\nامسحه من «تنزيلاتي» ونزّله من جديد"; return }
        // البثّ الخفيف 480p ما اشتغل ⇒ نفس القناة بالجودة العاديّة فورًا
        if liveCh != nil, url.path == "/hls480", let u2 = URL(string: url.absoluteString.replacingOccurrences(of: "/hls480?", with: "/hls?")) {
            setSource(u2, my: my, msg: "جارِ فتح القناة…"); return
        }
        // 2026-11-25: المزوّد يرسل بعض الـmp4 بثًّا (TS) ⇒ /vod يردّ 415 needs_convert ⇒ تحويل السيرفر المشترك /hlsvod
        if liveCh == nil, url.path == "/vod", !tsTried, let m = cur {
            tsTried = true
            Task { @MainActor in
                let c = await Self.code(url.absoluteString, range: "bytes=0-1023", timeout: 15)
                guard my == self.gen else { return }
                if c == 415 { self.setSource(URL(string: Cfg.base + "/hlsvod/\(m.kind)_\(m.id)_\(m.ext.lowercased())/master.m3u8"), my: my, start: start, msg: "نجهّز العمل — لحظات…") }
                else { self.retry(url, my: my, start: start) }
            }
            return
        }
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
        if liveCh == nil, Prefs.autoNext, index + 1 < queue.count { index += 1; queue[index].startAt = 0; start() }
        else { dismiss(animated: true) }
    }

    private func goNext() {
        guard liveCh == nil, index + 1 < queue.count else { return }
        save(force: true)
        index += 1; queue[index].startAt = 0; start()
    }

    private func tick(_ t: Double) {
        if !cues.isEmpty {
            let st = t - subOff
            let hit = cues.last { $0.s <= st && $0.e >= st }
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
        // 1.13: نبلّغ أصدقائي «يتفرّج/خلّصه» (مرّة كلّ ٩٠ث، بلا انتظار)
        Fr.report(m, t: t, d: d, ended: ended, last: index + 1 >= queue.count)
    }

    /// الترجمة العربيّة (نفس مصدر الموقع) — نرسمها بنفسنا بخطّ كبير
    /// اختيار المشاهد يتذكّر لكلّ عمل (المسلسل كلّه سوا) — حتى ما يعيد الاختيار بكلّ حلقة
    private func subPrefKey(_ m: Media) -> String { "dw_sub_\(m.kind)_\(m.card.id)" }

    private func loadSubs(_ m: Media, _ my: Int) async {
        subLoading = true; buildSubMenu()
        let offKey = "\(m.kind == "series" ? "series" : "movie")_\(m.id)_\(m.ext.lowercased())"
        async let off = Api.subOffset(offKey)
        let r = await Api.subtitles(kind: m.kind, id: m.id, title: m.title, season: m.season, episode: m.episode)
        let o = await off
        guard my == gen else { return }
        subLoading = false; subTracks = r.tracks; subHard = r.hard; subOff = o
        // محفوظ: -2 = أطفأها المشاهد، رقم = مسار اختاره. غير محفوظ ⇒ الأوّل تلقائيًّا (إلّا النسخة المدموجة: ترجمتها بالصورة)
        let saved = UserDefaults.standard.object(forKey: subPrefKey(m)) as? Int
        var pick = -1
        if let s = saved, s >= 0, s < r.tracks.count { pick = s }
        else if saved == nil, Prefs.subOn, !r.hard, !r.tracks.isEmpty { pick = 0 }
        buildSubMenu()
        if pick >= 0 { await selectSub(pick, my: my, remember: false) }
    }

    private func selectSub(_ i: Int, my: Int, remember: Bool = true) async {
        if remember, let m = cur { UserDefaults.standard.set(i < 0 ? -2 : i, forKey: subPrefKey(m)) }
        subSel = i; buildSubMenu()
        guard i >= 0, subTracks.indices.contains(i) else { cues = []; subLabel.text = nil; return }
        guard let u = URL(string: subTracks[i].url), let res = try? await Api.session.data(from: u), my == gen, subSel == i else { return }
        cues = PlayerVC.parse(String(decoding: res.0, as: UTF8.self)); subLabel.text = nil
        if cues.isEmpty { msgFlash("هذي الترجمة فارغة — جرّب غيرها من زرّ الترجمة") }
    }

    private func msgFlash(_ t: String) {
        msgLabel.text = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in if self?.msgLabel.text == t { self?.msgLabel.text = nil } }
    }

    private func shiftSub(_ d: Double) {
        subOff += d; buildSubMenu()
        msgFlash(String(format: "توقيت الترجمة: %+.1f ث", -subOff))
    }

    private func buildSubMenu() {
        let my = gen
        var items: [UIMenuElement] = []
        if subLoading {
            items.append(UIAction(title: "جارِ البحث عن ترجمة…", attributes: .disabled) { _ in })
        } else if subTracks.isEmpty {
            items.append(UIAction(title: "ما متوفّرة ترجمة عربيّة لهذا العمل بعد", attributes: .disabled) { _ in })
        } else {
            var tr: [UIMenuElement] = []
            for (i, t) in subTracks.enumerated() {
                tr.append(UIAction(title: t.label, state: subSel == i ? .on : .off) { [weak self] _ in
                    Task { @MainActor in await self?.selectSub(i, my: my) } })
            }
            items.append(UIMenu(title: subHard ? "الترجمة مدموجة بالصورة — تكدر تضيف وحدة:" : "إذا الترجمة غلط جرّب غيرها", options: .displayInline, children: tr))
            items.append(UIAction(title: "بدون ترجمة", image: UIImage(systemName: "xmark"), state: subSel < 0 ? .on : .off) { [weak self] _ in
                Task { @MainActor in await self?.selectSub(-1, my: my) } })
            if subSel >= 0 {
                let back = UIAction(title: "الترجمة متأخّرة — قدّمها ½ ث", image: UIImage(systemName: "backward")) { [weak self] _ in self?.shiftSub(-0.5) }
                let fwd = UIAction(title: "الترجمة سابقة — أخّرها ½ ث", image: UIImage(systemName: "forward")) { [weak self] _ in self?.shiftSub(0.5) }
                items.append(UIMenu(title: "التوقيت", options: .displayInline, children: [back, fwd]))
            }
        }
        subBtn.menu = UIMenu(title: "الترجمة", children: items)
        subBtn.alpha = subTracks.isEmpty && !subLoading ? 0.55 : 1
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
