import SwiftUI
import WebKit

// ═══════════════════════════════════════════════════════════════════════════
// MARK: - 1.12 (2026-12-07): إعلان — نفس أكواد الموقع عبر /adframe.html?slot=…
// الصفحة تبلّغ الارتفاع (postMessage → جسر dwAd)؛ 0 = ماكو إعلان ⇒ ما يطلع شي.
// مشتركين «دورلي بلس» ما يشوفون إعلانات. الضغط يفتح Safari برّا التطبيق.
// ═══════════════════════════════════════════════════════════════════════════
struct AdBox: View {
    let slot: String
    @ObservedObject private var acc = Account.shared
    @State private var h: CGFloat = 0
    var body: some View {
        if !acc.plusOn {
            VStack(alignment: .leading, spacing: 4) {
                if h > 0 { Text("إعلان").font(.cairo(11)).foregroundStyle(DW.tx3) }
                AdWeb(slot: slot, h: $h).frame(height: max(1, h))
            }
            .padding(.horizontal, 16).padding(.vertical, h > 0 ? 10 : 0)
        }
    }
}

private struct AdWeb: UIViewRepresentable {
    let slot: String
    @Binding var h: CGFloat
    func makeCoordinator() -> Co { Co(self) }
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = .all
        // الصفحة تنادي parent.postMessage بس لو داخل إطار؛ هنا نلتقط DWAd.fill عبر جسر
        let js = "window.DWAd={fill:function(h){try{webkit.messageHandlers.dwAd.postMessage(h)}catch(e){}}};"
        cfg.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        cfg.userContentController.add(context.coordinator, name: "dwAd")
        let w = WKWebView(frame: .zero, configuration: cfg)
        w.isOpaque = false; w.backgroundColor = .clear; w.scrollView.backgroundColor = .clear
        w.scrollView.isScrollEnabled = false
        w.navigationDelegate = context.coordinator; w.uiDelegate = context.coordinator
        if let u = URL(string: Cfg.base + "/adframe.html?slot=" + slot + "&app=ios") { w.load(URLRequest(url: u)) }
        return w
    }
    func updateUIView(_ v: WKWebView, context: Context) {}
    static func dismantleUIView(_ v: WKWebView, coordinator: Co) {
        v.configuration.userContentController.removeScriptMessageHandler(forName: "dwAd")
    }

    final class Co: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        let p: AdWeb
        init(_ p: AdWeb) { self.p = p }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            let v = (m.body as? NSNumber)?.doubleValue ?? 0
            DispatchQueue.main.async { self.p.h = CGFloat(min(650, max(0, v))) }
        }
        private func ext(_ u: URL?) { if let u, u.scheme?.hasPrefix("http") == true { UIApplication.shared.open(u) } }
        // الإطار الرئيسيّ إذا راح لبرّا دورلي بضغطة = ضغطة إعلان ⇒ Safari
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let host = a.request.url?.host ?? ""
            if a.targetFrame?.isMainFrame == true, !host.isEmpty, !host.hasSuffix("dawwirli.watch") {
                if a.navigationType == .linkActivated { ext(a.request.url) }
                decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }
        // نوافذ جديدة (target=_blank) — بس بضغطة المستخدم
        func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if a.navigationType == .linkActivated { ext(a.request.url) }
            return nil
        }
    }
}
