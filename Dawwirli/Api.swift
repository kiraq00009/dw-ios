import Foundation

/// كلّ النداءات لسيرفر دورلي (نفس مسارات الموقع وتطبيق الأندرويد). التشغيل كلّه عبر سيرفرنا.
enum Cfg { static let base = "https://premium.dawwirli.watch" }

struct Item: Identifiable, Hashable, Codable {
    var id: String; var kind: String; var name: String; var poster: String; var ext: String
    var backdrop: String = ""; var plot: String = ""; var year: String = ""; var rating: Double = 0; var q: String = ""
    var title: String { Api.clean(name) }
    var isSeries: Bool { kind == "series" }
}
struct Cat: Identifiable, Hashable { var id: String; var kind: String; var label: String; var art: String; var brand: String }
struct Row: Identifiable { var id: String { title }; var title: String; var items: [Item] = []; var cats: [Cat] = []; var all: String = ""; var allKind: String = ""; var total: Int = 0 }
struct Home { var hero: [Item]; var rows: [Row] }
struct Ep: Identifiable, Hashable { var id: String; var num: Int; var season: Int; var title: String; var ext: String; var still: String; var dur: Int }
struct SeriesInfo { var plot: String; var cast: String; var seasons: [Int]; var eps: [Ep] }
struct Channel: Identifiable, Hashable { var id: String; var name: String; var logo: String }
struct LiveGroup: Identifiable { var id: String { title }; var title: String; var channels: [Channel] }

typealias J = [String: Any]

enum Api {
    private static var cache = [String: Data]()
    private static let lock = NSLock()
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 25
        c.httpAdditionalHeaders = ["User-Agent": "Dawwirli-iOS/1.0"]
        return URLSession(configuration: c)
    }()

    static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }

    static func data(_ path: String, fresh: Bool = false) async throws -> Data {
        if !fresh { lock.lock(); let c = cache[path]; lock.unlock(); if let c { return c } }
        guard let u = URL(string: Cfg.base + path) else { throw URLError(.badURL) }
        let (d, r) = try await session.data(from: u)
        guard let h = r as? HTTPURLResponse, (200..<300).contains(h.statusCode) else { throw URLError(.badServerResponse) }
        lock.lock(); if cache.count > 300 { cache.removeAll() }; cache[path] = d; lock.unlock()
        return d
    }
    static func obj(_ path: String) async throws -> J {
        (try JSONSerialization.jsonObject(with: try await data(path)) as? J) ?? [:]
    }

    /// صور TMDB تمرّ بوكيل السيرفر — نفس الموقع
    static func img(_ u: String?, _ size: String = "w342") -> URL? {
        guard var s = u, !s.isEmpty else { return nil }
        if s.contains("image.tmdb.org") || s.contains("themoviedb.org") {
            s = s.replacingOccurrences(of: "/t/p/[^/]+/", with: "/t/p/\(size)/", options: .regularExpression)
            return URL(string: Cfg.base + "/api/img?u=" + enc(s))
        }
        if s.hasPrefix("/") { return URL(string: Cfg.base + s) }
        return URL(string: s)
    }

    /// المزوّدون يسبقون الأسماء برموز (AR| · EN - · [4K]) — ننظّفها مثل الموقع
    static func clean(_ n: String) -> String {
        var s = n
        let rx = ["^\\s*\\[[^\\]]{1,10}\\]\\s*", "^\\s*[A-Z]{2}[A-Z0-9\\- ]{0,12}\\|\\s*", "^\\s*[A-Z0-9]{1,4}(?:-[A-Z0-9]{1,5}){0,3}\\s*[-–]\\s+",
                  "\\[[^\\]]*\\]", "(?i)\\s*\\((?:US|UK|EG|SA|TR|IN|KR|JP|FR|DE|IT|ES|CN|RU)\\)\\s*$", "\\s*[-–]\\s*(19|20)\\d{2}\\s*$"]
        for r in rx { s = s.replacingOccurrences(of: r, with: "", options: .regularExpression) }
        s = s.replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespaces)
    }
    static func yearOf(_ n: String) -> String {
        guard let r = n.range(of: "(19|20)\\d{2}", options: .regularExpression) else { return "" }
        return String(n[r])
    }
    static func isAr(_ s: String) -> Bool { s.range(of: "[\\u0621-\\u064A]", options: .regularExpression) != nil }

    static func str(_ o: J, _ k: String) -> String {
        if let s = o[k] as? String { return s }
        if let n = o[k] as? NSNumber { return n.stringValue }
        return ""
    }
    static func item(_ o: J) -> Item {
        let k = str(o, "kind").isEmpty ? str(o, "_kind") : str(o, "kind")
        let name = str(o, "name").isEmpty ? str(o, "title") : str(o, "name")
        var y = str(o, "year"); if y.isEmpty || y == "0" { y = yearOf(name) }
        let poster = [str(o, "poster"), str(o, "icon"), str(o, "cover")].first { !$0.isEmpty } ?? ""
        let ext = str(o, "ext").isEmpty ? (str(o, "container_extension").isEmpty ? "mp4" : str(o, "container_extension")) : str(o, "ext")
        return Item(id: str(o, "id"), kind: k == "series" ? "series" : "movie", name: name, poster: poster, ext: ext,
                    backdrop: str(o, "backdrop"), plot: str(o, "plot"), year: y, rating: (o["rating"] as? NSNumber)?.doubleValue ?? 0, q: str(o, "q"))
    }
    static func items(_ a: Any?) -> [Item] {
        ((a as? [J]) ?? []).map(item).filter { !$0.poster.isEmpty && !$0.id.isEmpty }
    }
    static func cats(_ a: Any?) -> [Cat] {
        ((a as? [J]) ?? []).map { o in
            let art = (o["art"] as? [String])?.first ?? str(o, "img")
            return Cat(id: str(o, "id").isEmpty ? str(o, "cat") : str(o, "id"), kind: str(o, "kind").isEmpty ? "mixed" : str(o, "kind"),
                       label: str(o, "label").isEmpty ? str(o, "title") : str(o, "label"), art: art, brand: str(o, "brand"))
        }
    }

    static func home() async throws -> Home {
        let d = try await obj("/api/ar/home")
        var rows = [Row]()
        for r in (d["rows"] as? [J]) ?? [] {
            if str(r, "type") == "cards" { let cs = cats(r["cards"]); if !cs.isEmpty { rows.append(Row(title: str(r, "title"), cats: cs)) } }
            else { let its = items(r["items"]); if its.count >= 4 { rows.append(Row(title: str(r, "title"), items: its, all: str(r, "all"), allKind: str(r, "allKind").isEmpty ? "movies" : str(r, "allKind"), total: (r["total"] as? Int) ?? 0)) } }
        }
        return Home(hero: Array(items(d["hero"]).prefix(12)), rows: rows)
    }
    static func section(_ id: String) async throws -> [Row] {
        let d = try await obj("/api/section?id=\(id)")
        return ((d["groups"] as? [J]) ?? []).compactMap { g in let cs = cats(g["cards"]); return cs.isEmpty ? nil : Row(title: str(g, "title"), cats: cs) }
    }
    static func cat(_ id: String, _ kind: String, page: Int) async throws -> (items: [Item], pages: Int, total: Int) {
        let d = try await obj("/api/cat?id=\(enc(id))&kind=\(enc(kind))&page=\(page)")
        return (items(d["items"]), (d["pages"] as? Int) ?? 1, (d["total"] as? Int) ?? 0)
    }
    static func search(_ q: String) async throws -> [Item] {
        let d = try await obj("/api/search?q=" + enc(q))
        var seen = Set<String>(), out = [Item]()
        for o in (d["items"] as? [J]) ?? [] {
            let it = item(o); if it.poster.isEmpty { continue }
            let k = it.kind + ":" + (str(o, "_sk").isEmpty ? it.title : str(o, "_sk"))
            if seen.insert(k).inserted { out.append(it) }; if out.count >= 60 { break }
        }
        return out
    }
    static func arPlot(_ it: Item) async -> String {
        (try? await obj("/api/ar/plot?title=\(enc(it.title))&kind=\(it.kind)&year=\(enc(it.year))")).map { str($0, "plot") } ?? ""
    }
    static func backdrop(_ it: Item) async -> String {
        (try? await obj("/api/ar/backdrop?title=\(enc(it.title))&kind=\(it.kind)&year=\(enc(it.year))")).map { str($0, "backdrop") } ?? ""
    }
    static func movieInfo(_ id: String) async -> (cast: String, mins: Int, desc: String) {
        guard let d = try? await obj("/api/info?id=" + enc(id)), let inf = d["info"] as? J else { return ("", 0, "") }
        let c = str(inf, "cast").isEmpty ? str(inf, "actors") : str(inf, "cast")
        return (c, Int(str(inf, "episode_run_time")) ?? 0, str(inf, "description"))
    }
    static func similar(_ id: String) async -> [Item] {
        guard let d = try? await data("/api/ar/similar?kind=movies&id=" + enc(id)), let j = try? JSONSerialization.jsonObject(with: d) else { return [] }
        let a: Any? = (j as? [Any]) ?? (j as? J)?["items"]
        return Array(items(a).filter { $0.id != id }.prefix(20))
    }
    static func series(_ id: String) async throws -> SeriesInfo {
        let d = try await obj("/api/series_info?series_id=" + enc(id))
        let inf = (d["info"] as? J) ?? [:]
        let e = (d["episodes"] as? J) ?? [:]
        var eps = [Ep](), seasons = [Int]()
        for k in e.keys.sorted(by: { (Int($0) ?? 0) < (Int($1) ?? 0) }) {
            guard let arr = e[k] as? [J], !arr.isEmpty, let s = Int(k) else { continue }
            seasons.append(s)
            var list = [Ep]()
            for (i, o) in arr.enumerated() {
                let ei = (o["info"] as? J) ?? [:]
                let raw = clean(str(o, "title")).replacingOccurrences(of: "(?i)^.*?S\\d+E\\d+\\s*[-–]?\\s*", with: "", options: .regularExpression)
                list.append(Ep(id: str(o, "id"), num: Int(str(o, "episode_num")) ?? (i + 1), season: s, title: raw,
                               ext: str(o, "container_extension").isEmpty ? "mp4" : str(o, "container_extension"), still: str(ei, "movie_image"), dur: Int(str(ei, "duration_secs")) ?? 0))
            }
            eps += list.sorted { $0.num < $1.num }
        }
        return SeriesInfo(plot: str(inf, "plot"), cast: str(inf, "cast"), seasons: seasons, eps: eps)
    }
    static func live() async throws -> (ar: [LiveGroup], fr: [LiveGroup]) {
        let d = try await obj("/api/live/all")
        func groups(_ a: Any?) -> [LiveGroup] {
            ((a as? [J]) ?? []).compactMap { g in
                let ch = ((g["channels"] as? [J]) ?? []).map { Channel(id: str($0, "id"), name: str($0, "name"), logo: str($0, "logo")) }
                let t = clean(str(g, "title")); return ch.isEmpty ? nil : LiveGroup(title: t.isEmpty ? str(g, "title") : t, channels: ch)
            }
        }
        return (groups(d["arabic"]), groups(d["foreign"]))
    }
    /// «المختارة» — نفس دليل قسم التلفزيون بالموقع (صفوف ← فئات ← قنوات)
    static func livePicks() async -> [LiveGroup] {
        guard let d = try? await obj("/api/live/picks") else { return [] }
        var out = [LiveGroup]()
        for r in (d["rows"] as? [J]) ?? [] {
            for g in (r["cats"] as? [J]) ?? [] {
                let ch = ((g["channels"] as? [J]) ?? []).map { Channel(id: str($0, "id"), name: str($0, "name"), logo: str($0, "logo")) }
                var t = str(g, "title").trimmingCharacters(in: .whitespaces)
                if t.isEmpty { t = String(str(r, "title").split(separator: "-").first ?? "") }
                if !ch.isEmpty { out.append(LiveGroup(title: t, channels: ch)) }
            }
        }
        return out
    }
    /// «على الهواء الآن» — قنوات البنر ولها لقطات حيّة من السيرفر
    static func liveBanner() async -> [Channel] {
        guard let d = try? await obj("/api/live/banner") else { return [] }
        return ((d["items"] as? [J]) ?? []).filter { str($0, "state") == "live" && !str($0, "streamId").isEmpty }
            .map { Channel(id: str($0, "streamId"), name: str($0, "title"), logo: "") }
    }
    static func snap(_ id: String) -> URL? { URL(string: Cfg.base + "/api/live/snap?id=\(enc(id))&t=\(Int(Date().timeIntervalSince1970 / 120))") }
    /// كلّ مسارات الترجمة المتوفّرة (نفس الموقع) — المشاهد يختار بينها إذا الأولى ما طابقت
    static func subtitles(kind: String, id: String, title: String, season: Int?, episode: Int?) async -> (tracks: [(label: String, url: String)], hard: Bool) {
        var q = "/api/subtitles?id=\(enc(id))&kind=\(kind)&title=\(enc(title))"
        if let s = season { q += "&s=\(s)" }; if let e = episode { q += "&e=\(e)" }
        guard let d = try? await obj(q) else { return ([], false) }
        let tr: [(label: String, url: String)] = ((d["tracks"] as? [J]) ?? []).compactMap { t in
            let u = str(t, "url"); if u.isEmpty { return nil }
            return (str(t, "label").isEmpty ? "عربي" : str(t, "label"), u.hasPrefix("http") ? u : Cfg.base + u)
        }
        return (tr, (d["hardsub"] as? Bool) ?? false)
    }
    /// إزاحة الترجمة المحفوظة بالسيرفر (ملفّاتنا المحوّلة تبدأ متأخّرة شويّة عن الأصل)
    static func subOffset(_ key: String) async -> Double {
        guard let d = try? await obj("/api/sub_offset?key=\(enc(key))"), let o = (d["offset"] as? NSNumber)?.doubleValue, o.isFinite else { return 0 }
        return -abs(o)
    }
}

/// «قائمتي» و«أكمل المشاهدة» محليًّا على الجهاز
final class Store: ObservableObject {
    static let shared = Store()
    @Published var fav: [Item] = []
    @Published var resume: [String: ResumeRec] = [:]
    private let d = UserDefaults.standard
    init() {
        if let x = d.data(forKey: "fav"), let v = try? JSONDecoder().decode([Item].self, from: x) { fav = v }
        if let x = d.data(forKey: "resume"), let v = try? JSONDecoder().decode([String: ResumeRec].self, from: x) { resume = v }
    }
    func isFav(_ it: Item) -> Bool { fav.contains { $0.id == it.id && $0.kind == it.kind } }
    @discardableResult func toggle(_ it: Item) -> Bool {
        if isFav(it) { fav.removeAll { $0.id == it.id && $0.kind == it.kind } } else { fav.insert(it, at: 0) }
        if let x = try? JSONEncoder().encode(Array(fav.prefix(200))) { d.set(x, forKey: "fav") }
        return isFav(it)
    }
    func save(_ r: ResumeRec) {
        resume[r.key] = r
        if resume.count > 60 { let old = resume.values.sorted { $0.at < $1.at }.prefix(resume.count - 60); old.forEach { resume.removeValue(forKey: $0.key) } }
        if let x = try? JSONEncoder().encode(resume) { d.set(x, forKey: "resume") }
    }
    func pos(_ kind: String, _ id: String) -> ResumeRec? { resume["\(kind):\(id)"] }
    /// يمسح العمل من «أكمل المشاهدة» — للمسلسل كلّ حلقاته (حتى ما ترجع حلقة ثانية مكانها)
    func removeResume(_ r: ResumeRec) {
        let ks = resume.values.filter { $0.card.kind == r.card.kind && $0.card.id == r.card.id }.map(\.key)
        for k in ks.isEmpty ? [r.key] : ks { resume.removeValue(forKey: k) }
        if let x = try? JSONEncoder().encode(resume) { d.set(x, forKey: "resume") }
    }
    /// الأحدث أوّلًا، مسلسل واحد ببطاقة وحدة
    var continueList: [ResumeRec] {
        var seen = Set<String>()
        return resume.values.filter { $0.d > 0 && $0.t > 30 && $0.t / $0.d < 0.92 }.sorted { $0.at > $1.at }.filter { seen.insert($0.card.kind + $0.card.id).inserted }
    }
}

struct ResumeRec: Codable, Hashable {
    var kind: String; var id: String; var ext: String; var t: Double; var d: Double; var at: Double
    var card: Item          // الفيلم أو المسلسل (للبطاقة)
    var label: String = ""  // «م1 ح3»
    var key: String { "\(kind):\(id)" }
}
