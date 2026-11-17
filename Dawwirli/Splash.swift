import SwiftUI

/// شاشة الترحيب الجديدة (هويّة الموقع الرمّانيّة):
/// ١) جدار بوسترات خافت من مكتبتنا يتحرّك ببطء  ٢) اللوغو يتركّب قطعة قطعة (العمود ينزل، القاعدة تنزلق، الغطاء، الجوهرة تلفّ)
/// ٣) لمعة تعبر اللوغو + نبضة  ٤) «دورلي» و«Dawwirli»  ٥) الوصف والمزايا  ٦) أوّل فتحة: زرّ «ابدأ المشاهدة»؛ بعدها ثانية وحدة.
/// اللمس يتخطّاها، وتحترم «تقليل الحركة».
struct SplashView: View {
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var bar = 0.0
    @State private var foot = 0.0
    @State private var cap = 0.0
    @State private var gem = 0.0
    @State private var shine = false
    @State private var pulse = false
    @State private var glow = false
    @State private var word = false
    @State private var tagline = false
    @State private var feats = 0
    @State private var cta = false
    @State private var exit = false
    @State private var wall = false
    @State private var wallMove = false
    @State private var posters: [URL] = []
    @State private var finished = false
    @State private var firstRun = false
    private let featList: [(String, String)] = [("4k.tv.fill", "جودة 4K"), ("captions.bubble.fill", "ترجمة عربيّة"), ("dot.radiowaves.left.and.right", "تلفزيون مباشر"), ("arrow.down.circle.fill", "تنزيل بلا نت")]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                DW.bg.ignoresSafeArea()

                // ١) جدار البوسترات
                if !posters.isEmpty {
                    HStack(spacing: 12) {
                        ForEach(0..<4, id: \.self) { c in
                            VStack(spacing: 12) {
                                ForEach(0..<7, id: \.self) { r in
                                    AsyncImage(url: posters[(c * 7 + r) % posters.count]) { ph in
                                        if case .success(let i) = ph { i.resizable().aspectRatio(contentMode: .fill) } else { DW.s1 }
                                    }
                                    .frame(width: 112, height: 168).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                            }
                            .offset(y: wallMove ? (c % 2 == 0 ? -140 : 40) : (c % 2 == 0 ? 0 : -100))
                        }
                    }
                    .rotationEffect(.degrees(-12))
                    .scaleEffect(1.25)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .saturation(0.6)
                    .opacity(wall ? 0.30 : 0)
                    .overlay(RadialGradient(colors: [DW.bg.opacity(0.55), DW.bg.opacity(0.97)], center: .center, startRadius: 40, endRadius: geo.size.height * 0.55))
                    .allowsHitTesting(false)
                }

                // توهّج رمّانيّ خلف اللوغو
                Circle()
                    .fill(RadialGradient(colors: [DW.am.opacity(0.55), DW.am.opacity(0.12), Color.clear], center: .center, startRadius: 0, endRadius: 170))
                    .frame(width: 340, height: 340)
                    .blur(radius: 20)
                    .scaleEffect(glow ? 1 : 0.4).opacity(glow && !exit ? 0.9 : 0)
                    .offset(y: -geo.size.height * 0.12)

                VStack(spacing: 0) {
                    Spacer()
                    // ٢) اللوغو يتركّب
                    ZStack {
                        Circle().stroke(DW.am.opacity(0.5), lineWidth: 2)
                            .frame(width: 150, height: 150)
                            .scaleEffect(pulse ? 1.6 : 0.8).opacity(pulse ? 0 : 0.8)
                        DWMark(cap: cap, foot: foot, bar: bar, gem: gem)
                            .frame(width: 124, height: 124)
                            .overlay {
                                GeometryReader { g in
                                    LinearGradient(colors: [Color.clear, Color.white.opacity(0.7), Color.clear], startPoint: .leading, endPoint: .trailing)
                                        .frame(width: g.size.width * 0.35).rotationEffect(.degrees(20))
                                        .offset(x: shine ? g.size.width * 1.3 : -g.size.width * 0.6)
                                }
                                .mask(DWMark())
                                .environment(\.layoutDirection, .leftToRight)
                            }
                            .shadow(color: DW.am.opacity(0.5), radius: 26, y: 10)
                            .scaleEffect(exit ? 6 : 1)
                            .opacity(exit ? 0 : 1)
                    }
                    .frame(height: 170)

                    // ٤) الاسم
                    VStack(spacing: 2) {
                        Text("دورلي").font(.cairo(46, .bold)).foregroundStyle(DW.tx)
                        Text("DAWWIRLI").font(.system(size: 12, weight: .semibold)).tracking(word ? 6 : 16).foregroundStyle(DW.tx3)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .padding(.top, 14)
                    .opacity(word && !exit ? 1 : 0).offset(y: word ? 0 : 14).blur(radius: word ? 0 : 6)

                    // ٥) الوصف
                    VStack(spacing: 10) {
                        Text("أفلام ومسلسلات بلا حدود").font(.cairo(18, .semibold)).foregroundStyle(DW.tx)
                        HStack(spacing: 10) {
                            Capsule().fill(DW.am).frame(width: 20, height: 2)
                            Text("كلّ جديد بالعربي، بأعلى جودة، ومجّانًا").font(.cairo(13)).foregroundStyle(DW.tx2)
                            Capsule().fill(DW.am).frame(width: 20, height: 2)
                        }
                    }
                    .padding(.top, 18)
                    .opacity(tagline && !exit ? 1 : 0).offset(y: tagline ? 0 : 12)

                    // المزايا — شبكة ٢×٢ تطلع وحدة وحدة
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(featList.indices, id: \.self) { i in
                            HStack(spacing: 8) {
                                Image(systemName: featList[i].0).font(.system(size: 14, weight: .semibold)).foregroundStyle(DW.am)
                                    .frame(width: 30, height: 30).background(DW.am.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                Text(featList[i].1).font(.cairo(13, .semibold)).foregroundStyle(DW.tx).lineLimit(1).minimumScaleFactor(0.8)
                                Spacer(minLength: 0)
                            }
                            .padding(8)
                            .background(DW.s1.opacity(0.85), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DW.line))
                            .opacity(i < feats && !exit ? 1 : 0).offset(y: i < feats ? 0 : 10).scaleEffect(i < feats ? 1 : 0.9)
                        }
                    }
                    .padding(.horizontal, 28).padding(.top, 26)

                    Spacer()

                    // ٦) زرّ البداية (أوّل فتحة بس)
                    if firstRun {
                        VStack(spacing: 12) {
                            Button { finish() } label: {
                                HStack(spacing: 8) {
                                    Text("ابدأ المشاهدة").font(.cairo(17, .bold))
                                    Image(systemName: "arrow.left").font(.system(size: 15, weight: .bold))
                                }
                                .foregroundStyle(DW.onAm).frame(maxWidth: .infinity).frame(height: 56)
                                .background(DW.accGrad, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .shadow(color: DW.am.opacity(0.45), radius: 18, y: 8)
                            }
                            .buttonStyle(.plain)
                            Text("بلا اشتراك وبلا حساب — افتح وشوف").font(.cairo(12)).foregroundStyle(DW.tx3)
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, geo.safeAreaInsets.bottom + 26)
                        .opacity(cta && !exit ? 1 : 0).offset(y: cta ? 0 : 30)
                    } else {
                        Color.clear.frame(height: geo.safeAreaInsets.bottom + 40)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { if !firstRun || cta { finish() } }
        }
        .ignoresSafeArea()
        .onAppear(perform: run)
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        withAnimation(.easeIn(duration: 0.38)) { exit = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { done() }
    }

    private func assemble(_ t0: Double, speed: Double = 1) {
        withAnimation(.spring(response: 0.55 * speed, dampingFraction: 0.72).delay(t0)) { bar = 1 }
        withAnimation(.spring(response: 0.55 * speed, dampingFraction: 0.78).delay(t0 + 0.18 * speed)) { foot = 1 }
        withAnimation(.spring(response: 0.5 * speed, dampingFraction: 0.78).delay(t0 + 0.32 * speed)) { cap = 1 }
        withAnimation(.spring(response: 0.6 * speed, dampingFraction: 0.6).delay(t0 + 0.46 * speed)) { gem = 1 }
        withAnimation(.easeOut(duration: 1.0 * speed).delay(t0 + 0.2 * speed)) { glow = true }
        withAnimation(.easeOut(duration: 1.1).delay(t0 + 0.75 * speed)) { pulse = true }
        withAnimation(.easeInOut(duration: 1.0).delay(t0 + 0.8 * speed)) { shine = true }
    }

    private func run() {
        // البوسترات من الرئيسيّة (نفس الطلب ينخزن ⇒ الرئيسيّة تفتح فورًا بعد الترحيب)
        Task {
            if let h = try? await Api.home() {
                let all = (h.hero + h.rows.flatMap(\.items)).compactMap { Api.img($0.poster, "w342") }
                posters = Array(all.prefix(28))
                withAnimation(.easeOut(duration: 1.0)) { wall = true }
                withAnimation(.linear(duration: 10)) { wallMove = true }
            }
        }
        Prefs.launches += 1
        // نسخة 1.8 = شكل جديد ⇒ الترحيب الكامل يطلع مرّة وحدة لكلّ من حدّث
        let seen = UserDefaults.standard.bool(forKey: "dw_welcome_18")
        let quick = seen && Prefs.fastSplash
        if reduce {
            bar = 1; foot = 1; cap = 1; gem = 1; glow = true; word = true; tagline = true; feats = featList.count
            firstRun = !seen; cta = true
            UserDefaults.standard.set(true, forKey: "dw_welcome_18")
            if seen { DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { finish() } }
            return
        }
        if quick {
            assemble(0.05, speed: 0.6)
            withAnimation(.easeOut(duration: 0.4).delay(0.45)) { word = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) { finish() }
            return
        }
        firstRun = !seen
        UserDefaults.standard.set(true, forKey: "dw_welcome_18")
        assemble(0.2)
        withAnimation(.spring(response: 0.8, dampingFraction: 0.85).delay(1.15)) { word = true }
        withAnimation(.easeOut(duration: 0.7).delay(1.6)) { tagline = true }
        for i in 0..<featList.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.1 + Double(i) * 0.15) {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { feats = i + 1 }
            }
        }
        if firstRun {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(2.8)) { cta = true }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.2) { finish() }
        }
    }
}
