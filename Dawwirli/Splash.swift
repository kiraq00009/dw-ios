import SwiftUI

/// شاشة الترحيب (~١.٧ث): توهّج برتقاليّ ينفتح ⇒ الشعار يدخل بنابض ودوران خفيف ⇒ لمعة تعبر الشعار
/// ⇒ «Dawwirli» حرف حرف ⇒ تختفي بتكبير ناعم وتكشف التطبيق. تحترم «تقليل الحركة».
struct SplashView: View {
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var glow = false
    @State private var logoIn = false
    @State private var shine = false
    @State private var letters = 0
    @State private var tagline = false
    private let word = Array("Dawwirli")

    var body: some View {
        ZStack {
            DW.bg.ignoresSafeArea()
            // توهّج يتنفّس من ورا الشعار
            Circle()
                .fill(RadialGradient(colors: [Color(red: 1, green: 0.48, blue: 0).opacity(0.55), DW.am.opacity(0.18), .clear],
                                     center: .center, startRadius: 0, endRadius: 220))
                .frame(width: 440, height: 440)
                .scaleEffect(glow ? 1.15 : 0.3).opacity(glow ? 1 : 0)
                .blur(radius: 10)
                .offset(y: -40)

            VStack(spacing: 22) {
                Image("Logo").resizable().frame(width: 112, height: 112)
                    .overlay {
                        // لمعة ضوء تعبر الشعار
                        GeometryReader { g in
                            LinearGradient(colors: [Color.clear, Color.white.opacity(0.55), Color.clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: g.size.width * 0.45).rotationEffect(.degrees(20))
                                .offset(x: shine ? g.size.width * 1.3 : -g.size.width * 0.8)
                        }
                        .mask(Image("Logo").resizable())
                        .allowsHitTesting(false)
                    }
                    .shadow(color: Color(red: 1, green: 0.48, blue: 0).opacity(0.55), radius: logoIn ? 28 : 0, y: 10)
                    .scaleEffect(logoIn ? 1 : 0.55).rotationEffect(.degrees(logoIn ? 0 : -12)).opacity(logoIn ? 1 : 0)

                HStack(spacing: 0) {
                    ForEach(word.indices, id: \.self) { i in
                        Text(String(word[i]))
                            .font(.system(size: 38, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                            .opacity(i < letters ? 1 : 0).offset(y: i < letters ? 0 : 14).blur(radius: i < letters ? 0 : 6)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)

                Text("أفلام ومسلسلات وبثّ مباشر")
                    .font(.cairo(14, .semibold)).foregroundStyle(DW.tx2)
                    .opacity(tagline ? 1 : 0).offset(y: tagline ? 0 : 8)
            }
            .offset(y: -20)
        }
        .onAppear(perform: run)
    }

    private func run() {
        if reduce {
            glow = true; logoIn = true; letters = word.count; tagline = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { done() }
            return
        }
        withAnimation(.easeOut(duration: 0.6)) { glow = true }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.62).delay(0.1)) { logoIn = true }
        withAnimation(.easeInOut(duration: 0.7).delay(0.55)) { shine = true }
        for i in 0..<word.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45 + Double(i) * 0.055) {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { letters = i + 1 }
            }
        }
        withAnimation(.easeOut(duration: 0.4).delay(1.0)) { tagline = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.75) { done() }
    }
}
