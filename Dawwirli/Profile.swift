import SwiftUI

// MARK: - API: الدعم + المساعد (نفس نقاط الموقع)
extension Api {
    /// معرّف الجهاز (نفس فكرة dw_device_id بالموقع) — خيط الدعم مربوط بيه
    static var dev: String {
        if let d = UserDefaults.standard.string(forKey: "dw_dev") { return d }
        let d = "ios-" + UUID().uuidString.lowercased(); UserDefaults.standard.set(d, forKey: "dw_dev"); return d
    }
    static func fresh(_ path: String) async throws -> J {
        (try JSONSerialization.jsonObject(with: try await data(path, fresh: true)) as? J) ?? [:]
    }
    @discardableResult static func post(_ path: String, _ body: J) async throws -> J {
        guard let u = URL(string: Cfg.base + path) else { throw URLError(.badURL) }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (d, resp) = try await session.data(for: r)
        guard let h = resp as? HTTPURLResponse, (200..<300).contains(h.statusCode) else { throw URLError(.badServerResponse) }
        return (try? JSONSerialization.jsonObject(with: d) as? J) ?? [:]
    }
}

struct ChatMsg: Identifiable, Hashable { var id: String; var mine: Bool; var text: String; var img: String; var at: Double }

// MARK: - الملف الشخصي
struct ProfileView: View {
    @EnvironmentObject var store: Store
    @AppStorage("dw_chat_name") private var name = ""
    @State private var editing = false
    @StateObject private var acc = Account.shared
    @StateObject private var dl = DL.shared
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                // الرأس
                VStack(spacing: 10) {
                    ZStack {
                        Circle().fill(LinearGradient(colors: [Color(red: 1, green: 0.72, blue: 0.3), Color(red: 1, green: 0.42, blue: 0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 86, height: 86).shadow(color: Color(red: 1, green: 0.48, blue: 0).opacity(0.5), radius: 18, y: 8)
                        Text(String(name.trimmingCharacters(in: .whitespaces).first ?? "D")).font(.system(size: 36, weight: .black, design: .rounded)).foregroundStyle(DW.onAm)
                    }
                    if editing {
                        TextField("", text: $name, prompt: Text("اكتب اسمك").foregroundColor(DW.tx3))
                            .font(.cairo(17, .bold)).multilineTextAlignment(.center).foregroundStyle(Color.white)
                            .padding(10).background(DW.s2, in: RoundedRectangle(cornerRadius: 12)).frame(maxWidth: 240)
                            .onSubmit { editing = false }
                    } else {
                        Button { editing = true } label: {
                            HStack(spacing: 6) { Text(name.isEmpty ? "ضيف اسمك" : name).font(.cairo(20, .heavy)); Image(systemName: "pencil").font(.system(size: 13)) }
                                .foregroundStyle(Color.white)
                        }.buttonStyle(.plain)
                    }
                    HStack(spacing: 10) {
                        stat("\(store.fav.count)", "بقائمتي")
                        stat("\(store.continueList.count)", "أكمل المشاهدة")
                        stat("\(store.resume.count)", "شاهدتها")
                    }
                }
                .padding(.top, 10)

                group {
                    row("person.badge.key.fill", acc.signedIn ? "حسابي: \(acc.user)" : "تسجيل دخول / حساب جديد",
                        acc.signedIn ? "قائمتك تتزامن بين أجهزتك والموقع" : "احفظ قائمتك وكمّل من أيّ جهاز — نفس حساب الموقع", DW.green, dest: .account)
                    row("arrow.down.circle.fill", "تنزيلاتي", dl.done.isEmpty ? "نزّل وشوف بلا نت" : "\(dl.done.count) عمل على جهازك", Color(red: 0.25, green: 0.55, blue: 1), dest: .downloads)
                }
                group {
                    row("message.fill", "الدعم المباشر", "كلّم فريق دورلي — نردّ عليك هنا", DW.am, dest: .chat)
                    row("sparkles", "مساعد دورلي", "يختارلك شي يناسب مزاجك، ويدوّر لك", Color(red: 0.55, green: 0.45, blue: 1), dest: .bot)
                }
                group {
                    row("play.circle.fill", "أكمل المشاهدة", "\(store.continueList.count) عمل — تكدر تمسحهم عمل عمل", DW.green, dest: .resume)
                    row("bookmark.fill", "قائمتي", "\(store.fav.count) عمل محفوظ", Color(red: 0.3, green: 0.6, blue: 1), dest: .mine)
                }
                group {
                    row("gearshape.fill", "الإعدادات", "الترجمة، الحلقة التالية، سرعة الفتح", Color(white: 0.45), dest: .settings)
                }
                group {
                    ShareLink(item: URL(string: "https://premium.dawwirli.watch/")!, message: Text("شوف دورلي — أفلام ومسلسلات وبثّ مباشر ببلاش")) {
                        rowLabel("square.and.arrow.up.fill", "شارك دورلي", "ابعث التطبيق لأصدقائك", Color(red: 0.2, green: 0.8, blue: 0.75))
                    }.buttonStyle(.plain)
                    Link(destination: URL(string: "https://premium.dawwirli.watch/")!) {
                        rowLabel("globe", "موقع دورلي", "premium.dawwirli.watch", Color(white: 0.6))
                    }.buttonStyle(.plain)
                }
                VStack(spacing: 4) {
                    Image("Logo").resizable().frame(width: 34, height: 34).opacity(0.9)
                    Text("Dawwirli \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                        .font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(DW.tx3)
                    Text("منصّة البثّ الأولى في الشرق الأوسط").font(.cairo(11.5)).foregroundStyle(DW.tx3)
                }.padding(.top, 6).padding(.bottom, 20)
            }
            .padding(.horizontal, 16)
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("الملف").navigationBarTitleDisplayMode(.inline)
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 1) { Text(v).font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundStyle(Color.white); Text(l).font(.cairo(11)).foregroundStyle(DW.tx3) }
            .frame(maxWidth: .infinity).padding(.vertical, 10).background(DW.s1, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(white: 1, opacity: 0.07)))
    }
    private func group<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0) { c() }.background(DW.s1, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(white: 1, opacity: 0.07)))
    }
    private func row(_ ic: String, _ t: String, _ sub: String, _ c: Color, dest: Dest) -> some View {
        NavigationLink(value: dest) { rowLabel(ic, t, sub, c) }.buttonStyle(.plain)
    }
    private func rowLabel(_ ic: String, _ t: String, _ sub: String, _ c: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: ic).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.white)
                .frame(width: 36, height: 36).background(c.gradient, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 1) {
                Text(t).font(.cairo(15, .bold)).foregroundStyle(Color.white)
                Text(sub).font(.cairo(11.5)).foregroundStyle(DW.tx3).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold)).foregroundStyle(DW.tx3)
        }
        .padding(.horizontal, 14).padding(.vertical, 11).contentShape(Rectangle())
    }
}

// MARK: - أكمل المشاهدة (مع مسح عمل عمل)
struct ResumeView: View {
    @EnvironmentObject var store: Store
    @State private var confirmAll = false
    var body: some View {
        ScrollView {
            if store.continueList.isEmpty {
                Text("ما عندك شي تكمّله هسه.").font(.cairo(14)).foregroundStyle(DW.tx3).padding(.top, 60)
            }
            LazyVStack(spacing: 10) {
                ForEach(store.continueList, id: \.key) { r in
                    HStack(spacing: 12) {
                        Button { Player.resume(r) } label: {
                            HStack(spacing: 12) {
                                Color.clear.frame(width: 64, height: 92).overlay(Img(url: Api.img(r.card.poster))).clipShape(RoundedRectangle(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(r.card.title).font(.cairo(14.5, .bold)).foregroundStyle(Color.white).lineLimit(1)
                                    Text(r.label.isEmpty ? "بقي \(max(1, Int((r.d - r.t) / 60))) دقيقة" : r.label).font(.cairo(12)).foregroundStyle(DW.tx3)
                                    GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Color(white: 1, opacity: 0.15)); Capsule().fill(DW.am).frame(width: g.size.width * min(1, max(0.03, r.t / max(1, r.d)))) } }
                                        .frame(height: 4).environment(\.layoutDirection, .leftToRight)
                                }
                                Spacer(minLength: 0)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Button { withAnimation(.spring(response: 0.3)) { store.removeResume(r) } } label: {
                            Image(systemName: "trash").font(.system(size: 14, weight: .semibold)).foregroundStyle(DW.red)
                                .frame(width: 38, height: 38).background(DW.red.opacity(0.12), in: Circle())
                        }.buttonStyle(.plain)
                    }
                    .padding(10).background(DW.s1, in: RoundedRectangle(cornerRadius: 16))
                    .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }.padding(16)
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("أكمل المشاهدة").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !store.continueList.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) { Button("مسح الكلّ") { confirmAll = true }.font(.cairo(13, .bold)).foregroundStyle(DW.red) }
            }
        }
        .confirmationDialog("تمسح كلّ «أكمل المشاهدة»؟", isPresented: $confirmAll, titleVisibility: .visible) {
            Button("امسح الكلّ", role: .destructive) { withAnimation { store.continueList.forEach { store.removeResume($0) } } }
            Button("إلغاء", role: .cancel) {}
        }
    }
}

// MARK: - الدعم المباشر
struct ChatView: View {
    @AppStorage("dw_chat_name") private var name = ""
    @State private var msgs: [ChatMsg] = []
    @State private var text = ""
    @State private var sending = false
    @State private var err = ""
    @FocusState private var focus: Bool
    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { sp in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        bubble(ChatMsg(id: "hi", mine: false, text: "هلا بيك بدعم دورلي 👋\nاكتب مشكلتك أو طلبك، وفريقنا يردّ عليك هنا بأقرب وقت.", img: "", at: 0))
                        ForEach(msgs) { m in bubble(m).id(m.id) }
                        Color.clear.frame(height: 4).id("end")
                    }.padding(14)
                }
                .onChange(of: msgs.count) { _ in withAnimation { sp.scrollTo("end", anchor: .bottom) } }
            }
            if !err.isEmpty { Text(err).font(.cairo(12)).foregroundStyle(DW.red).padding(.bottom, 4) }
            VStack(spacing: 8) {
                if name.trimmingCharacters(in: .whitespaces).isEmpty {
                    TextField("", text: $name, prompt: Text("اسمك (حتى نعرف منو نكلّم)").foregroundColor(DW.tx3))
                        .font(.cairo(14)).foregroundStyle(Color.white).padding(12).background(DW.s2, in: RoundedRectangle(cornerRadius: 14))
                }
                HStack(spacing: 8) {
                    TextField("", text: $text, prompt: Text("اكتب رسالتك…").foregroundColor(DW.tx3), axis: .vertical)
                        .lineLimit(1...4).font(.cairo(14.5)).foregroundStyle(Color.white).focused($focus)
                        .padding(.horizontal, 14).padding(.vertical, 11).background(DW.s2, in: RoundedRectangle(cornerRadius: 20))
                    Button(action: send) {
                        Image(systemName: sending ? "hourglass" : "arrow.up").font(.system(size: 16, weight: .bold)).foregroundStyle(DW.onAm)
                            .frame(width: 44, height: 44).background(canSend ? DW.am : DW.am.opacity(0.35), in: Circle())
                    }.buttonStyle(.plain).disabled(!canSend)
                }
            }
            .padding(12).background(DW.s1)
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("الدعم المباشر").navigationBarTitleDisplayMode(.inline)
        .hidesTabs()
        .task {
            while !Task.isCancelled {           // نحدّث كلّ ٥ث طول ما الصفحة مفتوحة
                await load()
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
    }
    private var canSend: Bool { !sending && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !name.trimmingCharacters(in: .whitespaces).isEmpty }

    private func load() async {
        guard let d = try? await Api.fresh("/api/chat/me?dev=" + Api.enc(Api.dev)) else { return }
        let list = ((d["msgs"] as? [J]) ?? []).enumerated().map { i, o in
            ChatMsg(id: "\(i)-\(Api.str(o, "at"))", mine: Api.str(o, "f") == "u", text: Api.str(o, "t"), img: Api.str(o, "img"), at: (o["at"] as? NSNumber)?.doubleValue ?? 0)
        }
        if list != msgs { msgs = list }
        if (d["unread"] as? Bool) == true { _ = try? await Api.post("/api/chat/seen", ["dev": Api.dev]) }
    }
    private func send() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }
        sending = true; err = ""
        msgs.append(ChatMsg(id: "tmp-\(Date().timeIntervalSince1970)", mine: true, text: t, img: "", at: Date().timeIntervalSince1970 * 1000))
        text = ""
        Task {
            do { try await Api.post("/api/chat/send", ["dev": Api.dev, "text": t, "name": name, "contact": "iPhone"]) }
            catch { err = "ما وصلت الرسالة — تأكّد من النت وجرّب مرّة ثانية" }
            sending = false; await load()
        }
    }
    private func bubble(_ m: ChatMsg) -> some View {
        HStack {
            if m.mine { Spacer(minLength: 50) }
            VStack(alignment: .leading, spacing: 6) {
                if !m.img.isEmpty { AsyncImage(url: URL(string: m.img.hasPrefix("http") ? m.img : Cfg.base + m.img)) { $0.resizable().scaledToFit() } placeholder: { ProgressView() }.frame(maxWidth: 220).clipShape(RoundedRectangle(cornerRadius: 12)) }
                if !m.text.isEmpty { Text(m.text).font(.cairo(14.5)).foregroundStyle(m.mine ? DW.onAm : Color.white) }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(m.mine ? AnyShapeStyle(DW.am) : AnyShapeStyle(DW.s2), in: RoundedRectangle(cornerRadius: 18))
            if !m.mine { Spacer(minLength: 50) }
        }
    }
}

// MARK: - مساعد دورلي (مزاج ⇒ اختيارات من مكتبتنا، أو اكتب شي ⇒ بحث ذكيّ)
struct BotView: View {
    struct Mood: Hashable { let emoji: String; let name: String; let g: String }
    struct Line: Identifiable { let id = UUID(); var mine: Bool; var text: String; var items: [Item] = []; var support = false; var mood: Mood? = nil }
    @State private var lines: [Line] = []
    @State private var text = ""
    @State private var busy = false
    @State private var series = false
    @FocusState private var focus: Bool
    private let moods: [Mood] = [
        Mood(emoji: "💥", name: "أكشن", g: "28"), Mood(emoji: "😂", name: "كوميدي", g: "35"),
        Mood(emoji: "👻", name: "رعب", g: "27"), Mood(emoji: "❤️", name: "رومانسي", g: "10749"),
        Mood(emoji: "🎭", name: "دراما", g: "18"), Mood(emoji: "🚀", name: "خيال علمي", g: "878"),
        Mood(emoji: "🕵️", name: "جريمة", g: "80"), Mood(emoji: "👨‍👩‍👧", name: "عائلي", g: "10751"),
        Mood(emoji: "🍥", name: "أنيمي", g: "16"), Mood(emoji: "🌍", name: "وثائقي", g: "99")]
    private let grid = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ScrollViewReader { sp in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    moodPanel
                    ForEach(lines) { l in line(l).id(l.id) }
                    if busy {
                        HStack(spacing: 8) { avatar(28); ProgressView().tint(DW.am); Text("دا أدوّر لك…").font(.cairo(12.5)).foregroundStyle(DW.tx3) }
                    }
                    Color.clear.frame(height: 6).id("end")
                }
                .padding(.horizontal, 16).padding(.top, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: lines.count) { _ in withAnimation { sp.scrollTo("end", anchor: .bottom) } }
            .onChange(of: busy) { b in if b { withAnimation { sp.scrollTo("end", anchor: .bottom) } } }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { inputBar }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("مساعد دورلي").navigationBarTitleDisplayMode(.inline)
        .hidesTabs()
    }

    private func avatar(_ s: CGFloat) -> some View {
        Image(systemName: "sparkles").font(.system(size: s * 0.42, weight: .bold)).foregroundStyle(Color.white)
            .frame(width: s, height: s)
            .background(LinearGradient(colors: [Color(red: 0.62, green: 0.48, blue: 1), Color(red: 0.32, green: 0.25, blue: 0.9)], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
    }

    private var header: some View {
        HStack(spacing: 12) {
            avatar(48)
            VStack(alignment: .leading, spacing: 2) {
                Text("هلا! أني مساعد دورلي").font(.cairo(17, .heavy)).foregroundStyle(Color.white)
                Text("اختار مزاجك وأختارلك، أو اكتب اسم فلم أو ممثّل أو قصّة تتذكّرها.").font(.cairo(12.5)).foregroundStyle(DW.tx2).lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(LinearGradient(colors: [Color(red: 0.36, green: 0.28, blue: 0.9).opacity(0.32), DW.s1], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color(white: 1, opacity: 0.08)))
    }

    private func seg(_ t: String, _ on: Bool, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.cairo(12.5, .bold)).foregroundStyle(on ? DW.onAm : DW.tx2)
                .padding(.horizontal, 16).padding(.vertical, 6).background(on ? DW.am : Color.clear, in: Capsule())
        }.buttonStyle(.plain)
    }

    private var moodPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("شنو مزاجك اليوم؟").font(.cairo(15.5, .heavy)).foregroundStyle(Color.white)
                Spacer()
                HStack(spacing: 0) { seg("فلم", !series) { series = false }; seg("مسلسل", series) { series = true } }
                    .padding(3).background(DW.s2, in: Capsule())
            }
            LazyVGrid(columns: grid, spacing: 10) {
                ForEach(moods, id: \.self) { m in
                    Button { pick(m) } label: {
                        HStack(spacing: 10) {
                            Text(m.emoji).font(.system(size: 20)).frame(width: 38, height: 38)
                                .background(Color(white: 1, opacity: 0.07), in: RoundedRectangle(cornerRadius: 11))
                            Text(m.name).font(.cairo(14, .bold)).foregroundStyle(Color.white).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(8).background(DW.s1, in: RoundedRectangle(cornerRadius: 15))
                        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(white: 1, opacity: 0.08)))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(busy)
                }
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("", text: $text, prompt: Text("اسم فلم، ممثّل، أو «فلم عن…»").foregroundColor(DW.tx3))
                .font(.cairo(14.5)).foregroundStyle(Color.white).submitLabel(.send).onSubmit(ask).focused($focus)
                .padding(.horizontal, 16).frame(height: 44).background(DW.s2, in: Capsule())
                .overlay(Capsule().stroke(Color(white: 1, opacity: 0.08)))
            Button(action: ask) {
                Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold)).foregroundStyle(DW.onAm)
                    .frame(width: 44, height: 44).background(text.trimmingCharacters(in: .whitespaces).isEmpty ? DW.am.opacity(0.4) : DW.am, in: Circle())
            }.buttonStyle(.plain).disabled(busy)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder private func line(_ l: Line) -> some View {
        if l.mine {
            HStack {
                Spacer(minLength: 60)
                Text(l.text).font(.cairo(14.5, .semibold)).foregroundStyle(DW.onAm)
                    .padding(.horizontal, 14).padding(.vertical, 9).background(DW.am, in: RoundedRectangle(cornerRadius: 18))
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    avatar(28)
                    Text(l.text).font(.cairo(14.5)).foregroundStyle(Color.white)
                        .padding(.horizontal, 14).padding(.vertical, 9).background(DW.s2, in: RoundedRectangle(cornerRadius: 18))
                    Spacer(minLength: 30)
                }
                if !l.items.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(l.items) { it in NavigationLink(value: Dest.item(it)) { PosterCard(item: it, width: 116) }.buttonStyle(.plain) }
                        }.padding(.horizontal, 16)
                    }.padding(.horizontal, -16)
                    if let m = l.mood {
                        Button { pick(m, again: true) } label: {
                            HStack(spacing: 6) { Image(systemName: "arrow.triangle.2.circlepath"); Text("غيرهم من «\(m.name)»").font(.cairo(13.5, .bold)) }
                                .foregroundStyle(DW.am).frame(maxWidth: .infinity).frame(height: 42)
                                .background(DW.am.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(DW.am.opacity(0.3)))
                        }.buttonStyle(.plain).disabled(busy)
                    }
                }
                if l.support {
                    NavigationLink(value: Dest.chat) {
                        HStack(spacing: 6) { Image(systemName: "message.fill"); Text("اطلبه من الدعم").font(.cairo(14, .bold)) }
                            .foregroundStyle(DW.onAm).frame(maxWidth: .infinity).frame(height: 44).background(DW.am, in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private func pick(_ m: Mood, again: Bool = false) {
        guard !busy else { return }
        focus = false
        lines.append(Line(mine: true, text: again ? "غيرهم 🔄" : "\(m.emoji) \(m.name) — \(series ? "مسلسل" : "فلم")")); busy = true
        let kind = series ? "series" : "movie"
        Task {
            let d = try? await Api.fresh("/api/bot/pick?kind=\(kind)&g=\(m.g)")
            let its = Api.items(d?["items"]); busy = false
            lines.append(its.isEmpty ? Line(mine: false, text: "ما لكيت شي هسه بهذا المزاج 😕 جرّب مزاج ثاني من فوق.")
                                     : Line(mine: false, text: ["اخترتلك هذني 👇", "هذني يناسبون مزاجك 🔥", "شوف هذني، أعتقد راح يعجبوك"].randomElement()!, items: its, mood: m))
        }
    }
    private func ask() {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines); guard !q.isEmpty, !busy else { return }
        text = ""; lines.append(Line(mine: true, text: q)); busy = true
        Task {
            let d = try? await Api.fresh("/api/bot/find?q=" + Api.enc(q))
            let its = Api.items(d?["items"]); busy = false
            if its.isEmpty {
                lines.append(Line(mine: false, text: "ما لكيته بمكتبتنا 😕\nتريد أوصّل طلبك للإدارة حتى يضيفوه؟", support: true))
            } else {
                let lbl = Api.str(d ?? [:], "label")
                lines.append(Line(mine: false, text: lbl.isEmpty ? "لكيت هذني 👇" : "لكيت «\(lbl)» 👇", items: its))
            }
        }
    }
}

// MARK: - الإعدادات
struct SettingsView: View {
    @AppStorage("dw_sub_on") private var subOn = true
    @AppStorage("dw_sub_size") private var subSize = 1
    @AppStorage("dw_auto_next") private var autoNext = true
    @AppStorage("dw_fast_splash") private var fastSplash = true
    @State private var cleared = false
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                card("الترجمة") {
                    Toggle(isOn: $subOn) { label("captions.bubble.fill", "شغّل الترجمة العربيّة تلقائيًّا", "تكدر تطفّيها أو تبدّلها من زرّ الترجمة بالمشغّل") }.tint(DW.am)
                    Divider().overlay(Color(white: 1, opacity: 0.08))
                    VStack(alignment: .leading, spacing: 10) {
                        label("textformat.size", "حجم الترجمة", "يتطبّق من الفيلم الجاي")
                        Picker("", selection: $subSize) {
                            Text("صغير").tag(0); Text("وسط").tag(1); Text("كبير").tag(2)
                        }.pickerStyle(.segmented)
                    }
                }
                card("المشاهدة") {
                    Toggle(isOn: $autoNext) { label("forward.end.fill", "الحلقة التالية تلقائيًّا", "لمّا تخلص الحلقة تشتغل اللي بعدها") }.tint(DW.am)
                }
                card("التطبيق") {
                    Toggle(isOn: $fastSplash) { label("bolt.fill", "فتح سريع", "شعار قصير بدل الترحيب الطويل") }.tint(DW.am)
                    Divider().overlay(Color(white: 1, opacity: 0.08))
                    Button {
                        Api.clearCaches(); ImgCache.shared.clear(); cleared = true
                    } label: {
                        HStack {
                            label("trash.fill", cleared ? "تمّ المسح ✓" : "مسح الملفّات المؤقّتة", "الصور والصفحات المحفوظة — قائمتك وأكمل المشاهدة ما تنمسح")
                            Spacer()
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("الإعدادات").navigationBarTitleDisplayMode(.inline)
    }

    private func card<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.cairo(13, .bold)).foregroundStyle(DW.tx3).padding(.horizontal, 6)
            VStack(alignment: .leading, spacing: 12) { c() }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(DW.s1, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(white: 1, opacity: 0.07)))
        }
    }
    private func label(_ ic: String, _ t: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: ic).font(.system(size: 15, weight: .semibold)).foregroundStyle(DW.am).frame(width: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(t).font(.cairo(14.5, .bold)).foregroundStyle(Color.white)
                Text(sub).font(.cairo(11.5)).foregroundStyle(DW.tx3)
            }
        }
    }
}
