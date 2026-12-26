import SwiftUI
import WebKit

@main
struct DaniMailApp: App {
    var body: some Scene { WindowGroup { ContentView().preferredColorScheme(.dark) } }
}

struct ContentView: View {
    @AppStorage("DaniMailServer") private var saved = ""
    @State private var address = ""
    @State private var error = ""
    private var configured: String {
        let built = Bundle.main.object(forInfoDictionaryKey: "DaniMailURL") as? String ?? ""
        return built.isEmpty ? saved : built
    }
    private func valid(_ value: String) -> URL? {
        guard let url = URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", url.host != nil, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else { return nil }
        return url
    }
    var body: some View {
        ZStack {
            Color(red: 0.02, green: 0.04, blue: 0.075).ignoresSafeArea()
            if let url = valid(configured) {
                MailWebView(url: url).id(url)
            } else {
                VStack(spacing: 20) {
                    Image(systemName: "envelope.fill")
                        .font(.system(size: 56, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 110, height: 110)
                        .background(.blue.gradient, in: RoundedRectangle(cornerRadius: 27))
                    Text("DaniMail").font(.system(size: 43, weight: .bold))
                    Text("Connecter votre serveur").foregroundStyle(.secondary)
                    TextField("https://mail.votre-domaine.fr", text: $address)
                        .keyboardType(.URL).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().padding()
                        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                    Button { if let url = valid(address) { saved = url.absoluteString; error = "" } else { error = "Saisissez une adresse HTTPS valide." } } label: {
                        Text("Continuer").fontWeight(.semibold).frame(maxWidth: .infinity).padding()
                    }.buttonStyle(.borderedProminent)
                    Text(error).foregroundStyle(.red).font(.footnote)
                }.padding(30)
            }
        }
    }
}

struct MailWebView: UIViewRepresentable {
    let url: URL
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.02, green: 0.04, blue: 0.075, alpha: 1)
        web.scrollView.backgroundColor = web.backgroundColor
        web.allowsBackForwardNavigationGestures = true
        web.load(URLRequest(url: url))
        return web
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
        let url: URL
        private var downloads: [ObjectIdentifier: URL] = [:]
        init(url: URL) { self.url = url }
        private func sameOrigin(_ candidate: URL) -> Bool {
            candidate.scheme == "https" && candidate.host?.lowercased() == url.host?.lowercased() && (candidate.port ?? 443) == (url.port ?? 443)
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let candidate = navigationAction.request.url, sameOrigin(candidate) else { decisionHandler(.cancel); return }
            decisionHandler(navigationAction.shouldPerformDownload ? .download : .allow)
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            guard let candidate = navigationResponse.response.url, sameOrigin(candidate) else { decisionHandler(.cancel); return }
            let attachment = (navigationResponse.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().contains("attachment") ?? false
            decisionHandler(attachment || !navigationResponse.canShowMIMEType ? .download : .allow)
        }
        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }
        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let dest = dir.appendingPathComponent(URL(fileURLWithPath: suggestedFilename).lastPathComponent)
                downloads[ObjectIdentifier(download)] = dest
                completionHandler(dest)
            } catch { completionHandler(nil) }
        }
        func downloadDidFinish(_ download: WKDownload) {
            guard let dest = downloads.removeValue(forKey: ObjectIdentifier(download)) else { return }
            let controller = UIActivityViewController(activityItems: [dest], applicationActivities: nil)
            if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
               let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController {
                var top = root
                while let presented = top.presentedViewController { top = presented }
                controller.popoverPresentationController?.sourceView = top.view
                controller.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
                top.present(controller, animated: true)
            }
        }
        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) { downloads.removeValue(forKey: ObjectIdentifier(download)) }
    }
}
