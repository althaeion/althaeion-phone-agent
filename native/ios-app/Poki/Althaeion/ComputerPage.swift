import AVFoundation
import Photos
import SwiftUI
import UIKit
import UserNotifications
import WebKit

/// Althaeion, 24/12: "My computer". The same page as in a phone browser, served by the person's own computer, in this app, with what a
/// browser tab cannot do: no certificate warning (the scanned code carries the fingerprint), ring, notifications, screen and photos.
struct ComputerPage: View {
    @Bindable var link: ComputerLink
    @State private var scanning = false
    @State private var pasted = ""
    @State private var wrong = false
    @State private var bare = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if link.paired {
                VStack(spacing: 0) {
                    if !bare { bar }
                    ComputerWeb(link: link, bare: $bare).ignoresSafeArea(.container, edges: bare ? .all : .bottom)
                }
            } else { pairing }
            if link.ringing { ring }
        }
        .statusBarHidden(bare)
        .persistentSystemOverlays(bare ? .hidden : .automatic)
        .preferredColorScheme(link.paired ? .dark : nil)
        .sheet(isPresented: $scanning) { scanner }
    }

    private var bar: some View {
        HStack(spacing: 0) {
            round("chevron.down", "Close") { link.shown = false }
            Spacer()
            if link.screenShared {
                Button { link.stopScreen() } label: { Text("Your computer sees this iPhone. Stop").font(.allo(.footnote, .medium)).foregroundStyle(.white).padding(.horizontal, 12).frame(minHeight: 32).background(Color.white.opacity(0.14), in: Capsule()) }
                    .buttonStyle(.plain)
                Spacer()
            }
            Menu {
                Button("Scan another code", systemImage: "qrcode.viewfinder") { scanning = true }
                Button("Forget this computer", systemImage: "trash", role: .destructive) { link.page?.ask("Forget this computer?", "This iPhone will need a new code to connect again.", "Forget") { link.forget() } }
            } label: { glyph("ellipsis") }
                .accessibilityLabel(Text("More"))
        }
        .padding(.horizontal, 10).frame(height: 44)
    }

    private func glyph(_ name: String) -> some View { Image(systemName: name).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44).contentShape(.circle) }
    private func round(_ name: String, _ label: LocalizedStringKey, _ action: @escaping () -> Void) -> some View { Button(action: action) { glyph(name) }.buttonStyle(.plain).accessibilityLabel(Text(label)) }

    // MARK: Pairing

    private var pairing: some View {
        VStack(spacing: 0) {
            HStack { round("chevron.down", "Close") { link.shown = false }; Spacer() }.padding(.horizontal, 10)
            Spacer(minLength: 12)
            VStack(alignment: .leading, spacing: 14) {
                Text("My computer").font(.allo(.largeTitle, .semibold)).foregroundStyle(.white)
                Text("Talk to Omi, see and use your computer, share files, and make this iPhone its camera, microphone, game pad or second screen.")
                    .font(.allo(.body)).foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    Text("On your computer, open Althaeion, then Phone, then Pair a phone.").font(.allo(.body, .medium)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                    if PairingScanner.available {
                        Button { scanning = true } label: { Text("Scan the code").font(.allo(.body, .semibold)).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 50).background(.white, in: RoundedRectangle(cornerRadius: 14)) }.buttonStyle(.plain)
                    }
                    HStack(spacing: 8) {
                        TextField("", text: $pasted, prompt: Text("Or paste its link").foregroundStyle(.white.opacity(0.45))).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                            .foregroundStyle(.white).padding(.horizontal, 14).frame(minHeight: 48).overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.2)))
                        Button { take(pasted) } label: { Text("Open").font(.allo(.body, .semibold)).foregroundStyle(.white).padding(.horizontal, 16).frame(minHeight: 48).background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14)) }.buttonStyle(.plain).disabled(pasted.isEmpty)
                    }
                    if wrong { Text("This is not an Althaeion code.").font(.allo(.footnote)).foregroundStyle(Tint.redInk) }
                }
                .padding(18).overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.16))).padding(5).overlay(RoundedRectangle(cornerRadius: 27).stroke(.white.opacity(0.1)))
            }
            .padding(.horizontal, 20).frame(maxWidth: 560)
            Spacer(minLength: 12)
        }
        .environment(\.colorScheme, .dark)
    }

    private func take(_ text: String) { wrong = !(URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)).map { link.open(link: $0, scanned: true) } ?? false); if !wrong { pasted = ""; link.start() } }

    private var scanner: some View {
        NavigationStack {
            PairingScanner(accepts: { ComputerLink.Invitation($0) != nil }) { url in scanning = false; link.open(link: url, scanned: true); link.start() }
                .ignoresSafeArea().navigationTitle(Text("Scan the code")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { scanning = false } } }
                .safeAreaInset(edge: .bottom) { Text("On your computer: Althaeion, Phone, Pair a phone.").font(.allo(.footnote)).foregroundStyle(.secondary).padding().frame(maxWidth: .infinity).background(.bar) }
        }
    }

    private var ring: some View {
        VStack(spacing: 18) {
            Image(systemName: "iphone.radiowaves.left.and.right").font(.system(size: 44)).foregroundStyle(.white)
            Text("Your computer is looking for this iPhone").font(.allo(.title3, .semibold)).foregroundStyle(.white).multilineTextAlignment(.center)
            Button { link.quiet() } label: { Text("Stop").font(.allo(.body, .semibold)).foregroundStyle(.black).padding(.horizontal, 40).frame(minHeight: 50).background(.white, in: Capsule()) }.buttonStyle(.plain)
        }
        .padding(30).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.opacity(0.92).ignoresSafeArea())
    }
}

/// Puts the computer's page over the app, whatever is open under it.
struct ComputerPresenter: ViewModifier {
    let model: AppModel
    @Bindable private var link = ComputerLink.shared
    init(model: AppModel) { self.model = model }
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .background { Color.clear.fullScreenCover(isPresented: $link.shown) { ComputerPage(link: link) } }
            .onChange(of: link.ringing) { _, on in if on { link.shown = true } }
            .onChange(of: phase, initial: true) { _, now in
                guard now == .active else { return }
                #if DEBUG
                let forced = UserDefaults.standard.bool(forKey: "althaeionHands")   // the end-to-end test on a simulator
                #else
                let forced = false
                #endif
                link.automationOpen = { [weak model] in forced || model?.hasOpenInProcessSession ?? false }; link.start()
                if link.orderLater != nil { link.shown = true; link.page?.orderPending() }
            }
    }
}

private struct ComputerWeb: UIViewControllerRepresentable {
    var link: ComputerLink
    @Binding var bare: Bool
    func makeUIViewController(context: Context) -> ComputerPageController { ComputerPageController(link: link) { bare = $0 } }
    func updateUIViewController(_ page: ComputerPageController, context: Context) { page.bare = { bare = $0 } }
}

final class ComputerPageController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private let link: ComputerLink
    var bare: (Bool) -> Void
    private var web: WKWebView!
    private var ready = false
    /// The load that counts: a load replaced by another also "fails", and must not cover the new one.
    private var loading: WKNavigation?

    init(link: ComputerLink, bare: @escaping (Bool) -> Void) { self.link = link; self.bare = bare; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .default(); c.allowsInlineMediaPlayback = true; c.mediaTypesRequiringUserActionForPlayback = []
        c.applicationNameForUserAgent = "OmiApp/2.3.0"
        c.userContentController.add(Passing(self), name: "omi")
        c.userContentController.addUserScript(WKUserScript(source: Self.bridge, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web = WKWebView(frame: view.bounds, configuration: c)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]; web.isOpaque = false; web.backgroundColor = .black; web.scrollView.backgroundColor = .black
        web.scrollView.contentInsetAdjustmentBehavior = .never; web.scrollView.bounces = false
        web.navigationDelegate = self; web.uiDelegate = self
        #if DEBUG
        web.isInspectable = true
        #endif
        view.addSubview(web)
        link.page = self
        loadComputer()
    }

    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); UIApplication.shared.isIdleTimerDisabled = false; web.setAllMediaPlaybackSuspended(true) }

    func loadComputer() {
        guard isViewLoaded, let url = link.opening ?? link.home else { return }
        link.opening = nil; ready = false
        // Only a fragment changes (another code of the same computer): the page would not load again by itself.
        web.stopLoading(); loading = web.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    // MARK: What the page may ask (window.OmiApp, as in the Android app)

    /// The answers the page reads at once are kept in the page; the app writes them there.
    static let bridge = """
    (() => { if (window.OmiApp) return; const dire = (quoi, v) => { try { webkit.messageHandlers.omi.postMessage({ quoi, v: v === undefined ? null : v }); } catch (e) {} }; const E = { ecran: false, photos: false, lie: false, mains: false, reveil: false };
      window.__omiEtat = (o) => { Object.assign(E, o); if (window.__telReglages) window.__telReglages(); };
      window.OmiApp = { version: () => '2.3.0', plateforme: () => 'ios', lier: (j) => dire('lier', String(j || '')), lierPC: (m) => dire('macs', String(m || '')), allume: (o) => dire('allume', !!o), plein: (o) => dire('plein', !!o),
        notifier: (t, x) => dire('notifier', [String(t || ''), String(x || '')]), chercher: () => dire('chercher'), reveiller: () => { dire('reveiller'); return E.reveil; }, partageEcran: () => E.ecran, partagerEcran: (o) => dire('ecran', !!o), mainsActives: () => E.mains, reglagesMains: () => dire('mains'),
        partagePhotos: () => E.photos, partagerPhotos: (o) => dire('photos', !!o), resteLie: () => E.lie, resterLie: (o) => dire('lie', !!o) }; })();
    """

    private func tell(_ script: String) { web.evaluateJavaScript("(\(script)), 0", completionHandler: nil) }

    private func sayState() {
        let on: [String: Any] = ["ecran": link.sharesScreen && link.automationOpen(), "photos": link.photosAllowed, "lie": link.staysLinked, "mains": link.automationOpen(), "reveil": link.atHome && !link.macs.isEmpty && HomeNetwork.address() != nil]
        guard let d = try? JSONSerialization.data(withJSONObject: on) else { return }
        tell("window.__omiEtat && window.__omiEtat(\(String(decoding: d, as: UTF8.self)))")
    }

    private func isComputer(_ host: String?, _ port: Int?) -> Bool { guard let host else { return false }; return link.host == (port == nil || port == 0 || port == 443 ? host : "\(host):\(port ?? 0)") }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let from = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame, from.protocol == "https", isComputer(from.host, from.port), let body = message.body as? [String: Any], let what = body["quoi"] as? String else { return }
        let yes = body["v"] as? Bool ?? false, text = body["v"] as? String ?? ""
        switch what {
        case "lier": if text.isEmpty || text.range(of: "^[A-Za-z0-9_-]{20,200}$", options: .regularExpression) != nil { if link.token != text { link.token = text }; link.start(); if !text.isEmpty { askNotifications() } }; sayState()
        case "macs": if text.range(of: "^([0-9a-f]{2}(:[0-9a-f]{2}){5},?){0,4}$", options: .regularExpression) != nil { link.macs = text }; sayState()
        case "allume": UIApplication.shared.isIdleTimerDisabled = yes
        case "plein": bare(yes)
        case "notifier": if let t = body["v"] as? [String], t.count == 2, UIApplication.shared.applicationState != .active { link.notify(t[0], t[1]) }
        case "chercher": Task { let before = link.host, found = await link.search(); if found { if before != link.host { link.opening = movedPage() }; loadComputer() } else { tell("window.__pasTrouve && window.__pasTrouve(\(HomeNetwork.address() != nil))") } }
        case "reveiller": _ = link.wake()
        case "mains": ask("Turn Althaeion on first", "Your computer sees and uses this iPhone through Althaeion Agent. Close this page, turn it on, then come back here.", "Close this page") { [link] in link.shown = false }
        case "ecran":
            if !yes { link.sharesScreen = false; link.stopScreen(); sayState() } else {
                ask("Show this iPhone on your computer?", "Your computer will see this screen and can tap and type for you, while Althaeion is on. A notice stays on the iPhone, with a way to stop.", "Allow") { [weak self] in self?.link.sharesScreen = true; self?.sayState() }
            }
        case "photos":
            if !yes { link.sharesPhotos = false; sayState() } else {
                ask("Show your photos on your computer?", "Your computer lists them small; a photo is copied there only when you choose it.", "Allow") { [weak self] in
                    PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in Task { @MainActor in self?.link.sharesPhotos = true; self?.sayState() } }
                }
            }
        case "lie": link.staysLinked = yes; sayState()
        default: break
        }
    }

    /// Another address is another storage for the page: its token goes with it.
    private func movedPage() -> URL? { link.token.isEmpty ? nil : URL(string: "https://\(link.host)/#jeton=\(link.token)") }

    private func askNotifications() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "althaeionHands") { return } // the end-to-end test: nobody is there to answer
        #endif
        UNUserNotificationCenter.current().getNotificationSettings { s in if s.authorizationStatus == .notDetermined { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in } } }
    }

    func orderPending() {
        guard ready, let type = link.orderLater, type.range(of: "^[a-z]{2,20}$", options: .regularExpression) != nil else { return }
        link.orderLater = nil
        tell("window.__telOrdre && window.__telOrdre({type:'\(type)'})")
    }

    func ask(_ title: String, _ text: String, _ yes: String, _ then: @escaping () -> Void) {
        let a = UIAlertController(title: title, message: text, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); a.addAction(UIAlertAction(title: yes, style: .default) { _ in then() })
        (presentedViewController ?? self).present(a, animated: true)
    }

    // MARK: The page

    func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        guard link.atHome, isComputer(space.host, space.port) else { return (.performDefaultHandling, nil) }
        return PinnedSession.answer(challenge, pin: link.pin)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        if action.targetFrame?.isMainFrame == false || url.scheme == "about" || url.scheme == "blob" { return .allow }
        if url.scheme == "https", isComputer(url.host(), url.port) { return action.targetFrame == nil ? .cancel : .allow }
        if url.scheme == "omi" { link.open(link: url); return .cancel }
        if ["https", "http", "mailto", "tel"].contains(url.scheme ?? "") { await UIApplication.shared.open(url) }
        return .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView.url?.scheme == "https" else { return }   // not the waiting page: the search goes on
        ready = true; sayState()
        Task { try? await Task.sleep(for: .seconds(1.2)); orderPending() }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard let current = loading, navigation === current, !ready else { return }   // a refused certificate is a "cancelled" load too
        web.loadHTMLString(Self.away, baseURL: nil)
        Task {
            while !ready, loading === current, view.window != nil {
                let before = link.host
                if await link.search() { if before != link.host { link.opening = movedPage() }; loadComputer(); return }
                try? await Task.sleep(for: .seconds(8))
            }
        }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { loadComputer() }

    private static let away = """
    <!doctype html><meta name=viewport content="width=device-width,initial-scale=1"><style>body{background:#000;color:#fff;font:17px/1.5 -apple-system;margin:0;height:100vh;display:grid;place-content:center;padding:28px;box-sizing:border-box}h1{font-size:26px;font-weight:600;margin:0 0 10px}p{color:#ffffffb3;margin:0}</style><h1>Looking for your computer</h1><p>Is it on, with Althaeion open, and is this iPhone on the same Wi-Fi? This page opens by itself when it answers.</p>
    """

    /// The phone as camera and microphone: only the page of the PAIRED computer; iOS asks the person for itself.
    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin, initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        frame.isMainFrame && origin.protocol == "https" && isComputer(origin.host, origin.port) ? .grant : .deny
    }

    /// The bridge must not keep the page alive.
    private final class Passing: NSObject, WKScriptMessageHandler {
        weak var to: ComputerPageController?
        init(_ to: ComputerPageController) { self.to = to }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { to?.userContentController(controller, didReceive: message) }
    }
}
