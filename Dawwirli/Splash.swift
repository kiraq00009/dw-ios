import SwiftUI

/// شاشة الترحيب السينمائيّة (~٢.٧ث، اللمس يتخطّاها):
/// ١) شعاع ضوء برتقاليّ ينفتح بالعرض  ٢) جدار بوسترات مائل يتحرّك بالخلفيّة (من مكتبتنا الحقيقيّة)
/// ٣) الشعار يلفّ بالعمق ويستقرّ بهالة  ٤) «Dawwirli» تنضمّ حروفها مع لمعة  ٥) «منصّة البثّ الأولى في الشرق الأوسط»
/// ٦) الخروج: الشعار يندفع نحو الكاميرا ويكشف التطبيق. تحترم «تقليل الحركة».
struct SplashView: View {
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var beam = false
    @State private var wall = false
    @State private var wallMove = false
    @State private var logoIn = false
    @State private var halo = false
    @State private var word = false
    @State private var shine = false
    @State private var tagline = false
    @State private var exit = false
    @State private var feats = 0
    private let featList: [(String, String)] = [("4k.tv.fill", "4K"), ("captions.bubble.fill", "ترجمة عربيّة"), ("dot.radiowaves.left.and.right", "بثّ مباشر"), ("gift.fill", "مجّانًا")]
    @State private var posters: [URL] = []
    @State private var finished = false

    private let orange2 = Color(red: 1, green: 0.48, blue: 0)

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()

                // ٢) جدار البوسترات المائل
                if !posters.isEmpty {
                    HStack(spacing: 12) {
                        ForEach(0..<4, id: \.self) { c in
                            VStack(spacing: 12) {
                                ForEach(0..<7, id: \.self) { r in
                                    AsyncImage(url: posters[(c * 7 + r) % posters.count]) { ph in
                                        if case .success(let i) = ph { i.resizable().aspectRatio(contentMode: .fill) } else { Color(white: 0.08) }
                                    }
                                    .frame(width: 118, height: 177).clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                            }
                            .offset(y: wallMove ? (c % 2 == 0 ? -160 : 60) : (c % 2 == 0 ? 0 : -100))
                        }
                    }
                    .rotationEffect(.degrees(-14))
                    .scaleEffect(1.25)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .opacity(wall ? 0.42 : 0)
                    .overlay(
                        RadialGradient(colors: [Color.black.opacity(0.35), Color.black.opacity(0.92)], center: .center, startRadius: 60, endRadius: geo.size.height * 0.6)
                    )
                    .allowsHitTesting(false)
                }

                // ١) شعاع الضوء
                Capsule()
                    .fill(LinearGradient(colors: [Color.clear, DW.am, Color.white, DW.am, Color.clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: beam ? geo.size.width * 1.1 : 4, height: 2)
                    .shadow(color: orange2, radius: 18)
                    .shadow(color: DW.am.opacity(0.8), radius: 40)
                    .opacity(beam && !logoIn ? 1 : 0)
                    .offset(y: -70)

                VStack(spacing: 18) {
                    // ٣) الشعار مع الهالة
                    ZStack {
                        Circle()
                            .fill(RadialGradient(colors: [orange2.opacity(0.7), DW.am.opacity(0.2), Color.clear], center: .center, startRadius: 0, endRadius: 150))
                            .frame(width: 300, height: 300)
                            .scaleEffect(halo ? 1.1 : 0.4).opacity(halo ? 1 : 0)
                            .blur(radius: 12)
                        Image("Logo").resizable().frame(width: 118, height: 118)
                            .overlay {
                                GeometryReader { g in
                                    LinearGradient(colors: [Color.clear, Color.white.opacity(0.65), Color.clear], startPoint: .leading, endPoint: .trailing)
                                        .frame(width: g.size.width * 0.4).rotationEffect(.degrees(22))
                                        .offset(x: shine ? g.size.width * 1.4 : -g.size.width * 0.9)
                                }
                                .mask(Image("Logo").resizable())
                            }
                            .shadow(color: orange2.opacity(0.6), radius: 30, y: 12)
                            .rotation3DEffect(.degrees(logoIn ? 0 : 75), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                            .scaleEffect(exit ? 7 : (logoIn ? 1 : 0.6))
                            .opacity(logoIn ? (exit ? 0 : 1) : 0)
                    }
                    .frame(height: 160)

                    // ٤) الاسم — الحروف تنضمّ من تباعد كبير، ولمعة برتقاليّة تعبرها
                    Text("Dawwirli")
                        .font(.system(size: 44, weight: .black, design: .rounded))
                        .tracking(word ? 1 : 22)
                        .foregroundStyle(LinearGradient(colors: [Color.white, Color(red: 1, green: 0.86, blue: 0.62), Color.white], startPoint: .leading, endPoint: .trailing))
                        .overlay {
                            GeometryReader { g in
                                LinearGradient(colors: [Color.clear, DW.am.opacity(0.9), Color.clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: g.size.width * 0.35)
                                    .offset(x: shine ? g.size.width : -g.size.width * 0.4)
                            }
                            .mask(Text("Dawwirli").font(.system(size: 44, weight: .black, design: .rounded)).tracking(word ? 1 : 22))
                        }
                        .opacity(word && !exit ? 1 : 0).blur(radius: word ? 0 : 8)
                        .environment(\.layoutDirection, .leftToRight)

                    // ٥) الوصف
                    VStack(spacing: 8) {
                        Text("منصّة البثّ الأولى في الشرق الأوسط")
                            .font(.cairo(17, .heavy)).foregroundStyle(Color.white)
                        HStack(spacing: 10) {
                            Capsule().fill(DW.am).frame(width: 22, height: 2)
                            Text("أفلام ومسلسلات وبثّ مباشر — بلا حدود").font(.cairo(13, .semibold)).foregroundStyle(DW.tx2)
                            Capsule().fill(DW.am).frame(width: 22, height: 2)
                        }
                    }
                    .opacity(tagline && !exit ? 1 : 0).offset(y: tagline ? 0 : 12)

                    // ٦) المزايا — تطلع وحدة وحدة
                    HStack(spacing: 8) {
                        ForEach(featList.indices, id: \.self) { i in
                            HStack(spacing: 5) {
                                Image(systemName: featList[i].0).font(.system(size: 11, weight: .bold)).foregroundStyle(DW.am)
                                Text(featList[i].1).font(.cairo(11.5, .bold)).foregroundStyle(Color.white)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Color(white: 1, opacity: 0.06), in: Capsule()).overlay(Capsule().stroke(DW.am.opacity(0.35)))
                            .opacity(i < feats && !exit ? 1 : 0).offset(y: i < feats ? 0 : 10).scaleEffect(i < feats ? 1 : 0.85)
                        }
                    }
                    .padding(.top, 6)
                }
                .offset(y: -10)
            }
            .contentShape(Rectangle())
            .onTapGesture { finish() }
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

    private func run() {
        // البوسترات من الرئيسيّة (نفس الطلب ينخزن ⇒ الرئيسيّة تفتح فورًا بعد الترحيب)
        Task {
            if let h = try? await Api.home() {
                let all = (h.hero + h.rows.flatMap(\.items)).compactMap { Api.img($0.poster, "w342") }
                posters = Array(all.prefix(28))
                withAnimation(.easeOut(duration: 0.9)) { wall = true }
                withAnimation(.linear(duration: 8)) { wallMove = true }
            }
        }
        // الترحيب الطويل لأوّل فتحة بس؛ بعدها شعار سريع (ثانية وحدة) حتى التطبيق يفتح بسرعة
        Prefs.launches += 1
        let quick = Prefs.launches > 1 && Prefs.fastSplash
        if reduce || quick {
            beam = true; halo = true; word = true; tagline = true
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { logoIn = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { finish() }
            return
        }
        withAnimation(.easeOut(duration: 0.7)) { beam = true }
        withAnimation(.spring(response: 1.0, dampingFraction: 0.72).delay(0.7)) { logoIn = true }
        withAnimation(.easeOut(duration: 1.2).delay(0.75)) { halo = true }
        withAnimation(.spring(response: 1.1, dampingFraction: 0.85).delay(1.35)) { word = true }
        withAnimation(.easeInOut(duration: 1.2).delay(1.75)) { shine = true }
        withAnimation(.easeOut(duration: 0.7).delay(2.2)) { tagline = true }
        for i in 0..<featList.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.9 + Double(i) * 0.18) {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { feats = i + 1 }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.7) { finish() }
    }
}
