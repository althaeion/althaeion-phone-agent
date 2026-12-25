import AudioToolbox
import AVFoundation
import CryptoKit
import Foundation
import ImageIO
import Network
import Observation
import Photos
import PokiCore
import Security
import UIKit
import UserNotifications

/// Althaeion, 24/12: the link with the computer this iPhone is paired with (Althaeion on the computer, page Phone).
///
/// The iPhone ASKS the computer (`GET /api/ordres`, held open), nothing listens here. The home network only, and only the
/// computer whose certificate was in the scanned code (its SHA-256 is pinned). Ring, notifications and arrivals are always
/// answered; the screen and the photos only after a yes given in this app. Away from home, the page alone works, by the
/// person's own relay.
@MainActor
@Observable
final class ComputerLink {
    static let shared = ComputerLink()
    nonisolated static let port = 47697

    /// The computer's page is on the screen.
    var shown = false
    private(set) var host: String
    private(set) var ringing = false
    private(set) var screenShared = false
    /// The address the page opens next: the scanned one, once, then the computer's own page.
    @ObservationIgnored var opening: URL?
    /// What the computer asked while the page was not there yet.
    @ObservationIgnored var orderLater: String?

    /// Whether Poki's own automation is on: the computer sees and taps through it.
    @ObservationIgnored var automationOpen: () -> Bool = { false }
    @ObservationIgnored weak var page: ComputerPageController?

    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private var asking: Task<Void, Never>?
    @ObservationIgnored private var showing: Task<Void, Never>?
    @ObservationIgnored private var ringer: Ringer?
    @ObservationIgnored private let awake = KeepAlive()
    /// While the computer watches: iOS would freeze this app as soon as another one is opened from the computer.
    @ObservationIgnored private let awakeForScreen = KeepAlive()
    @ObservationIgnored private var session: PinnedSession?
    @ObservationIgnored private var searched = Date.distantPast

    private init() { host = UserDefaults.standard.string(forKey: "althaeion.host") ?? "" }

    // MARK: What is kept (this app's own storage; the token in the Keychain)

    var paired: Bool { !host.isEmpty }
    var pin: String { store.string(forKey: "althaeion.pin") ?? "" }
    var token: String {
        get { ComputerToken.read() }
        set { ComputerToken.write(newValue) }
    }
    var sharesScreen: Bool { get { store.bool(forKey: "althaeion.screen") } set { store.set(newValue, forKey: "althaeion.screen") } }
    var sharesPhotos: Bool { get { store.bool(forKey: "althaeion.photos") } set { store.set(newValue, forKey: "althaeion.photos") } }
    var staysLinked: Bool { get { store.bool(forKey: "althaeion.stay") } set { store.set(newValue, forKey: "althaeion.stay"); keepAwake() } }
    var macs: String { get { store.string(forKey: "althaeion.macs") ?? "" } set { store.set(newValue, forKey: "althaeion.macs") } }
    var photosAllowed: Bool { sharesPhotos && [.authorized, .limited].contains(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }
    var screenAllowed: Bool { sharesScreen && automationOpen() }
    var atHome: Bool { host.hasSuffix(":\(Self.port)") }

    var home: URL? { URL(string: "https://\(host)\(atHome ? "/" : "/telephone")") }

    // MARK: Pairing

    /// The code shown on the computer: `omi://192.168.1.20:47697/#p=…&c=<hex>` or `http://192.168.1.20:47697/i/…#p=…&c=<base64url>`.
    struct Invitation: Equatable {
        var host: String
        var page: URL
        /// SHA-256 of the computer's certificate, lowercase hex; empty for a relay (an ordinary certificate).
        var pin: String

        nonisolated init?(_ url: URL) {
            guard let scheme = url.scheme?.lowercased(), ["omi", "http", "https"].contains(scheme), let name = url.host(), !name.isEmpty else { return nil }
            var parts: [String: String] = [:]
            for part in (url.fragment ?? "").split(separator: "&") {
                let pair = part.split(separator: "=", maxSplits: 1).map(String.init)
                if pair.count == 2 { parts[pair[0]] = pair[1] }
            }
            let word = parts["p"].map { ("p", $0) } ?? parts["jeton"].map { ("jeton", $0) }
            guard let word, word.1.range(of: "^[A-Za-z0-9_-]{20,200}$", options: .regularExpression) != nil else { return nil }
            var extra = ""
            if let code = parts["code"], code.range(of: "^[0-9]{6}$", options: .regularExpression) != nil { extra = "&code=\(code)" }
            if url.port == 47697, Self.isLocal(name) {
                guard let pin = Self.hex(parts["c"] ?? ""), let page = URL(string: "https://\(name):47697/#\(word.0)=\(word.1)\(extra)") else { return nil }
                (host, self.page, self.pin) = ("\(name):47697", page, pin)
            } else {
                // The person's own relay, away from home: an ordinary certificate, checked by iOS.
                guard scheme != "http", url.port == nil, url.path() == "/telephone", name.contains("."), let page = URL(string: "https://\(name)/telephone#\(word.0)=\(word.1)\(extra)") else { return nil }
                (host, self.page, pin) = (name, page, "")
            }
        }

        nonisolated static func isLocal(_ name: String) -> Bool {
            let n = name.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
            guard n.count == 4 else { return false }
            return n[0] == 10 || n[0] == 127 || (n[0] == 192 && n[1] == 168) || (n[0] == 172 && (16...31).contains(n[1])) || (n[0] == 169 && n[1] == 254)
        }

        /// The fingerprint as the code carries it: 64 hex digits, or base64url.
        nonisolated static func hex(_ text: String) -> String? {
            if text.range(of: "^[0-9A-Fa-f]{64}$", options: .regularExpression) != nil { return text.lowercased() }
            var b = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            while b.count % 4 != 0 { b += "=" }
            guard let d = Data(base64Encoded: b), d.count == 32 else { return nil }
            return d.map { String(format: "%02x", $0) }.joined()
        }
    }

    /// A link this app takes (`omi://…`). A link from elsewhere never moves this iPhone to another computer without a question.
    @discardableResult
    func open(link url: URL, scanned: Bool = false) -> Bool {
        guard let invitation = Invitation(url) else { return false }
        if !scanned, paired, invitation.host != host || invitation.pin != pin {
            shown = true
            Task {
                for _ in 0..<30 where page?.view.window == nil { try? await Task.sleep(for: .seconds(0.1)) }
                page?.ask("Connect to this computer?", "This iPhone is linked to \(host). Continue only if you just connected it yourself to \(invitation.host).", "Connect") { [weak self] in self?.accept(invitation) }
            }
            return true
        }
        accept(invitation)
        return true
    }

    private func accept(_ invitation: Invitation) {
        if invitation.pin != pin { token = "" }
        store.set(invitation.host, forKey: "althaeion.host"); store.set(invitation.pin, forKey: "althaeion.pin")
        host = invitation.host; session = nil; opening = invitation.page; shown = true
        page?.loadComputer()
    }

    func forget() {
        stopScreen(); quiet(); token = ""
        for key in ["host", "pin", "screen", "photos", "stay", "macs"] { store.removeObject(forKey: "althaeion.\(key)") }
        host = ""; session = nil; opening = nil; asking?.cancel(); asking = nil; keepAwake()
    }

    // MARK: Listening

    func start() {
        #if DEBUG
        // The end-to-end test on a simulator pairs and agrees without a hand (scripts/althaeion-mock-computer.mjs).
        if let link = store.string(forKey: "althaeionLink"), let url = URL(string: link), !paired { open(link: url, scanned: true) }
        #endif
        keepAwake()
        guard paired, asking == nil || asking?.isCancelled == true else { return }
        asking = Task { [weak self] in await self?.ask() }
    }

    private func keepAwake() { if paired, staysLinked { try? awake.start() } else { awake.stop() } }

    private func ask() async {
        var wait = 2.0
        while !Task.isCancelled {
            guard atHome, !token.isEmpty, !pin.isEmpty else { try? await Task.sleep(for: .seconds(5)); continue }
            let began = Date()
            UIDevice.current.isBatteryMonitoringEnabled = true
            let level = UIDevice.current.batteryLevel, charging = [.charging, .full].contains(UIDevice.current.batteryState)
            let can = "sonner,taire,notif,arrivee,camera" + (screenAllowed ? ",ecran" : "") + (photosAllowed ? ",photos,photo" : "")
            let answer = try? await call("GET", "/api/ordres?sait=\(can)" + (level < 0 ? "" : "&batterie=\(Int(level * 100))&charge=\(charging ? 1 : 0)"), seconds: 40)
            if let answer, answer.status == 200 {
                wait = 2
                let orders = (answer.json["ordres"] as? [[String: Any]]) ?? []
                for order in orders { Task { await self.carryOut(order) } }
                if orders.isEmpty, Date().timeIntervalSince(began) < 1 { try? await Task.sleep(for: .seconds(1.5)) }
                continue
            }
            if let answer, answer.status == 401 || answer.status == 404 { try? await Task.sleep(for: .seconds(60)); continue }
            if wait >= 32, Date().timeIntervalSince(searched) > 300 { searched = Date(); if await search() { wait = 2; continue } }
            try? await Task.sleep(for: .seconds(wait)); wait = min(60, wait * 2)
        }
    }

    private func carryOut(_ order: [String: Any]) async {
        let id = (order["id"] as? NSNumber)?.int64Value ?? 0
        let title = order["titre"] as? String ?? "", text = order["texte"] as? String ?? ""
        var reply: [String: Any] = ["ok": true]
        switch order["type"] as? String {
        case "sonner": ring()
        case "taire": quiet()
        case "notif": notify([order["appli"] as? String ?? "", title].filter { !$0.isEmpty }.joined(separator: " · "), text); return
        case "arrivee": notify(title, text); return
        case "camera":
            orderLater = "camera"
            if UIApplication.shared.applicationState == .active { shown = true; page?.orderPending() } else { notify("Your computer asks for this camera", "Tap to open it. Nothing is seen before you start it.") }
        case "finecran": stopScreen(); return
        case "ecran":
            guard screenAllowed else {
                reply = ["ok": false, "reason": sharesScreen ? "On the iPhone, open Althaeion and turn it on." : "On the iPhone, open Althaeion, My computer, Settings, and turn on “Screen on my computer”."]; break
            }
            await done(id, reply); startScreen(); return
        case "photos":
            if photosAllowed { reply = await PhotoShelf.list(from: max(0, (order["debut"] as? NSNumber)?.intValue ?? 0)) }
            else { reply = ["ok": false, "reason": "On the iPhone, open Althaeion, My computer, Settings, and turn on “Photos on my computer”."] }
        case "photo":
            if photosAllowed { reply = await send(photo: order["photo"] as? String ?? "") } else { reply = ["ok": false, "reason": "Not allowed on the iPhone."] }
        default: reply = ["ok": false, "reason": "Update the app on this iPhone."]
        }
        await done(id, reply)
    }

    private func done(_ id: Int64, _ reply: [String: Any]) async { _ = try? await call("POST", "/api/ordres/fait?id=\(id)", json: reply, seconds: 20) }

    // MARK: Ring, notifications

    private func ring() {
        quiet(); ringing = true
        ringer = Ringer { [weak self] in self?.quiet() }
        notify("Your computer is looking for this iPhone", "Open Althaeion and tap Stop when you have it.", id: "althaeion.ring")
    }

    func quiet() {
        ringer?.stop(); ringer = nil; ringing = false
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["althaeion.ring"])
    }

    func notify(_ title: String, _ text: String, id: String = UUID().uuidString) {
        let content = UNMutableNotificationContent(); content.title = title; content.body = text; content.sound = .default
        content.threadIdentifier = "althaeion.computer"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    // MARK: The screen on the computer

    func stopScreen() { showing?.cancel() }

    private func startScreen() {
        guard showing == nil else { return }
        screenShared = true; try? awakeForScreen.start()
        notify("Your computer is seeing this iPhone", "Open Althaeion, My computer, to stop it.", id: "althaeion.screen")
        let hands = PhoneHands()
        showing = Task { [weak self] in
            var word = "", misses = 0
            while !Task.isCancelled, let self, self.screenAllowed, misses < 5 {
                let began = Date()
                let picture = await hands.picture()
                if let refused = picture.refused, word.isEmpty { word = refused }
                var path = "/api/ecran-tel?" + (picture.jpeg == nil ? "l=0" : "l=\(picture.width)&h=\(picture.height)")
                if !word.isEmpty { path += "&raison=" + (word.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "") }
                word = ""
                guard let answer = try? await self.call("POST", path, body: picture.jpeg ?? Data(), type: "image/jpeg", seconds: 10) else { misses += 1; try? await Task.sleep(for: .seconds(0.7)); continue }
                guard answer.status == 200 else { break }
                misses = 0
                guard answer.json["encore"] as? Bool == true else { self.screenEnded(); return }
                for gesture in (answer.json["gestes"] as? [[String: Any]]) ?? [] { if let refused = await hands.carryOut(gesture, on: picture) { word = refused } }
                let rest = (picture.jpeg == nil ? 0.8 : 0.12) - Date().timeIntervalSince(began)
                if rest > 0 { try? await Task.sleep(for: .seconds(rest)) }
            }
            guard let self else { return }
            _ = try? await Task { try await self.call("POST", "/api/ecran-tel/fin", json: [:], seconds: 5) }.value
            self.screenEnded()
        }
    }

    private func screenEnded() {
        showing = nil; screenShared = false; awakeForScreen.stop()
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["althaeion.screen"])
    }

    // MARK: Photos

    private func send(photo id: String) async -> [String: Any] {
        guard let original = await PhotoShelf.original(id) else { return ["ok": false, "reason": "This photo is not on the iPhone any more."] }
        let name = original.name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "photo.jpg"
        guard let answer = try? await call("POST", "/api/portail?nom=\(name)", body: original.data, type: original.type, seconds: 60), answer.status == 200, answer.json["ok"] as? Bool == true else {
            return ["ok": false, "reason": "The computer did not take this photo."]
        }
        return ["ok": true, "nom": answer.json["nom"] as? String ?? original.name]
    }

    // MARK: Requests, and finding the computer again

    struct Answer { var status: Int; var data: Data; var json: [String: Any] { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:] } }

    private func call(_ method: String, _ path: String, json: [String: Any], seconds: Double) async throws -> Answer {
        try await call(method, path, body: try JSONSerialization.data(withJSONObject: json), type: "application/json", seconds: seconds)
    }

    private func call(_ method: String, _ path: String, body: Data? = nil, type: String? = nil, seconds: Double) async throws -> Answer {
        guard atHome, !pin.isEmpty, let url = URL(string: "https://\(host)\(path)") else { throw URLError(.notConnectedToInternet) }
        let link = session ?? PinnedSession(pin: pin); session = link
        var request = URLRequest(url: url, timeoutInterval: seconds); request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let type { request.setValue(type, forHTTPHeaderField: "Content-Type") }
        let data: Data, response: URLResponse
        if let body { (data, response) = try await link.session.upload(for: request, from: body) } else { (data, response) = try await link.session.data(for: request) }
        return Answer(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
    }

    /// The router gave the computer another address: the known one first, then the 254 of this home network. Its certificate is the proof.
    func search() async -> Bool {
        let pin = self.pin
        guard atHome, !pin.isEmpty else { return paired }
        let known = host.replacingOccurrences(of: ":\(Self.port)", with: "")
        if await PinnedSession.isThere(known, pin: pin, seconds: 3) { return true }
        guard let mine = HomeNetwork.address() else { return false }
        let base = mine.split(separator: ".").prefix(3).joined(separator: ".")
        let others = (1..<255).map { "\(base).\($0)" }.filter { $0 != mine && $0 != known }
        let found: String? = await withTaskGroup(of: String?.self) { group in
            var next = others.makeIterator()
            for _ in 0..<32 { if let a = next.next() { group.addTask { await PinnedSession.isThere(a, pin: pin, seconds: 1.5) ? a : nil } } }
            for await answer in group {
                if let answer { group.cancelAll(); return answer }
                if let a = next.next() { group.addTask { await PinnedSession.isThere(a, pin: pin, seconds: 1.5) ? a : nil } }
            }
            return nil
        }
        guard let found else { return false }
        host = "\(found):\(Self.port)"; store.set(host, forKey: "althaeion.host")
        return true
    }

    /// The standard packet that wakes a sleeping computer. iOS keeps broadcast for apps Apple allows it to: it goes to the computer's last address.
    func wake() -> Bool {
        let cards = macs.split(separator: ",").map { $0.split(separator: ":").compactMap { UInt8($0, radix: 16) } }.filter { $0.count == 6 }
        guard atHome, HomeNetwork.address() != nil, !cards.isEmpty else { return false }
        let to = NWEndpoint.Host(host.replacingOccurrences(of: ":\(Self.port)", with: ""))
        for card in cards {
            let packet = Data(repeating: 0xff, count: 6) + Data((0..<16).flatMap { _ in card })
            let line = NWConnection(host: to, port: 9, using: .udp); line.start(queue: .global())
            line.send(content: packet, completion: .contentProcessed { _ in DispatchQueue.global().asyncAfter(deadline: .now() + 1) { line.cancel() } })
        }
        return true
    }
}

/// The token of this iPhone on the computer.
@MainActor
private enum ComputerToken {
    /// Also kept for this run: a build without a signature has no Keychain, and the page gives the token again at the next opening.
    private static var kept: String?
    private static let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.althaeion.computer", kSecAttrAccount as String: "token"]
    static func read() -> String {
        if let kept { return kept }
        var q = query; q[kSecReturnData as String] = true; var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return "" }
        let value = String(decoding: d, as: UTF8.self); kept = value
        return value
    }
    static func write(_ value: String) {
        kept = value
        SecItemDelete(query as CFDictionary); guard !value.isEmpty else { return }
        var q = query; q[kSecValueData as String] = Data(value.utf8); q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Accepts ONE certificate: the one of the computer whose code was scanned.
final class PinnedSession: NSObject, URLSessionDelegate, @unchecked Sendable {
    private let pin: String
    private(set) var session: URLSession!
    init(pin: String) {
        self.pin = pin; super.init()
        let c = URLSessionConfiguration.ephemeral; c.waitsForConnectivity = false; c.httpMaximumConnectionsPerHost = 4; c.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }
    static func fingerprint(_ trust: SecTrust) -> String? {
        guard let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first else { return nil }
        return SHA256.hash(data: SecCertificateCopyData(leaf) as Data).map { String(format: "%02x", $0) }.joined()
    }
    static func answer(_ challenge: URLAuthenticationChallenge, pin: String) -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust, let trust = challenge.protectionSpace.serverTrust else { return (.performDefaultHandling, nil) }
        return !pin.isEmpty && fingerprint(trust) == pin ? (.useCredential, URLCredential(trust: trust)) : (.cancelAuthenticationChallenge, nil)
    }
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let a = Self.answer(challenge, pin: pin); completionHandler(a.0, a.1)
    }
    static func isThere(_ address: String, pin: String, seconds: Double) async -> Bool {
        guard let url = URL(string: "https://\(address):\(ComputerLink.port)/") else { return false }
        let link = PinnedSession(pin: pin); defer { link.session.invalidateAndCancel() }
        var request = URLRequest(url: url, timeoutInterval: seconds); request.httpMethod = "HEAD"
        return (try? await link.session.data(for: request)) != nil
    }
}

/// This iPhone's address on the Wi-Fi, or nil.
enum HomeNetwork {
    static func address() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&list) == 0 else { return nil }; defer { freeifaddrs(list) }
        var at = list, found: String?
        while let i = at {
            defer { at = i.pointee.ifa_next }
            guard let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), String(cString: i.pointee.ifa_name).hasPrefix("en") else { continue }
            var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(a, socklen_t(a.pointee.sa_len), &name, socklen_t(name.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let text = String(cString: name)
            if ComputerLink.Invitation.isLocal(text), !text.hasPrefix("127."), !text.hasPrefix("169.") { found = found ?? text }
        }
        return found
    }
}

/// Rings aloud, also with the silent switch on, thirty seconds at most.
@MainActor
private final class Ringer {
    private var player: AVAudioPlayer?
    private var beat: Timer?, end: Timer?
    init(over: @escaping @MainActor @Sendable () -> Void) {
        let audio = AVAudioSession.sharedInstance()
        if ![.playback, .playAndRecord].contains(audio.category) { try? audio.setCategory(.playback, options: [.mixWithOthers]) }
        try? audio.setActive(true)
        player = try? AVAudioPlayer(data: Self.tone); player?.numberOfLoops = -1; player?.volume = 1; player?.play()
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        beat = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { _ in AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
        end = Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { _ in Task { @MainActor in over() } }
    }
    func stop() { player?.stop(); player = nil; beat?.invalidate(); end?.invalidate() }

    /// Two notes and a silence, made here: 1.2 s of 16-bit sound at 22 050 Hz.
    static let tone: Data = {
        let rate = 22_050, count = rate * 12 / 10; var d = Data()
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + count * 2); d.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(count * 2)
        for i in 0..<count {
            let t = Double(i) / Double(rate), note: Double = t < 0.35 ? 1318.5 : t < 0.7 ? 1760.0 : 0, into = t.truncatingRemainder(dividingBy: 0.35)
            let rise: Double = min(1, into * 60), fall: Double = min(1, max(0, (0.35 - into) * 30))
            let v: Double = note == 0 ? 0 : sin(2 * Double.pi * note * t) * rise * fall * 0.95
            withUnsafeBytes(of: Int16(v * 32_000).littleEndian) { d.append(contentsOf: $0) }
        }
        return d
    }()
}

/// The person's gallery, as the computer shows it: small pictures first, the original only when it is chosen.
private enum PhotoShelf {
    static func list(from start: Int) async -> [String: Any] {
        final class Small: @unchecked Sendable { var text = "" }
        return await Task.detached(priority: .userInitiated) { () -> [String: Any] in
            let options = PHFetchOptions(); options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            let all = PHAsset.fetchAssets(with: .image, options: options); var out: [[String: Any]] = []
            let asking = PHImageRequestOptions(); asking.isSynchronous = true; asking.resizeMode = .fast; asking.deliveryMode = .fastFormat; asking.isNetworkAccessAllowed = false
            // A photo just taken has no ready-made miniature yet: the fast request then finds nothing (PHPhotosError 3303) — make one from the photo itself.
            let making = PHImageRequestOptions(); making.isSynchronous = true; making.resizeMode = .fast; making.deliveryMode = .highQualityFormat; making.isNetworkAccessAllowed = false
            for i in start..<max(start, min(all.count, start + 40)) {
                let asset = all.object(at: i), small = Small()
                for options in [asking, making] where small.text.isEmpty {
                    PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 260, height: 260), contentMode: .aspectFill, options: options) { image, _ in small.text = image?.jpegData(compressionQuality: 0.68)?.base64EncodedString() ?? "" }
                }
                out.append(["id": asset.localIdentifier, "nom": PHAssetResource.assetResources(for: asset).first?.originalFilename ?? "photo.jpg", "jpeg": small.text])
            }
            return ["ok": true, "photos": out, "suite": all.count > start + 40]
        }.value
    }
    static func original(_ id: String) async -> (data: Data, name: String, type: String)? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let name = PHAssetResource.assetResources(for: asset).first?.originalFilename ?? "photo.jpg"
        let asking = PHImageRequestOptions(); asking.isNetworkAccessAllowed = true; asking.deliveryMode = .highQualityFormat; asking.version = .current
        return await withCheckedContinuation { next in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: asking) { data, kind, _, _ in
                guard let data else { next.resume(returning: nil); return }
                let heic = kind?.contains("heic") == true, png = kind?.contains("png") == true
                next.resume(returning: (data, name, heic ? "image/heic" : png ? "image/png" : "image/jpeg"))
            }
        }
    }
}

/// Sees and touches this iPhone for the person at the computer, through Poki's own in-process automation.
private final class PhoneHands: @unchecked Sendable {
    struct Picture { var jpeg: Data?; var width = 0, height = 0; var points = CGSize.zero; var refused: String? }
    private let transport = InProcessWDA()
    private lazy var runner = Runner(url: URL(string: "http://127.0.0.1:8100")!, transport: transport)

    func picture() async -> Picture {
        if (try? await transport.fetchDirectLocked(timeout: 3)) == true { return Picture(refused: "The iPhone is locked. Unlock it by hand.") }
        guard let shot = try? await transport.fetchDirectScreenshot(timeout: 5), let size = try? await transport.fetchDirectScreenSize(timeout: 3), size.width > 0,
              let source = CGImageSourceCreateWithData(shot.data as CFData, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1400, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary),
              let jpeg = UIImage(cgImage: small).jpegData(compressionQuality: 0.6) else { return Picture(refused: "The iPhone is busy. One moment.") }
        return Picture(jpeg: jpeg, width: small.width, height: small.height, points: CGSize(width: size.width, height: size.height))
    }

    /// Nil when it was done; otherwise what the person at the computer reads.
    func carryOut(_ gesture: [String: Any], on picture: Picture) async -> String? {
        guard picture.width > 0 else { return nil }
        let w = Double(picture.points.width), h = Double(picture.points.height)
        func number(_ key: String) -> Double { (gesture[key] as? NSNumber)?.doubleValue ?? 0 }
        func x(_ key: String) -> JSON { .number(number(key) * w / Double(picture.width)) }
        func y(_ key: String) -> JSON { .number(number(key) * h / Double(picture.height)) }
        do {
            switch gesture["type"] as? String {
            case "tapxy": _ = try await runner.call("POST", "/wda/tap", ["x": x("x"), "y": y("y")])
            case "longxy": _ = try await runner.call("POST", "/wda/touchAndHold", ["x": x("x"), "y": y("y"), "duration": .number(0.9)], timeout: 6)
            case "swipexy":
                let across = hypot((number("x2") - number("x1")) * w / Double(picture.width), (number("y2") - number("y1")) * h / Double(picture.height))
                _ = try await runner.call("POST", "/wda/pressAndDragWithVelocity", ["fromX": x("x1"), "fromY": y("y1"), "toX": x("x2"), "toY": y("y2"), "pressDuration": .number(0.02), "velocity": .number(max(80, across / max(0.06, number("ms") / 1000))), "holdDuration": .number(0)], timeout: 6)
            case "back": _ = try await runner.call("POST", "/wda/pressAndDragWithVelocity", ["fromX": .number(1), "fromY": .number(h * 0.5), "toX": .number(w * 0.7), "toY": .number(h * 0.5), "pressDuration": .number(0.02), "velocity": .number(1400), "holdDuration": .number(0)], timeout: 6)
            case "home": _ = try await runner.call("POST", "/wda/homescreen", timeout: 6)
            case "recents": _ = try await runner.call("POST", "/wda/pressAndDragWithVelocity", ["fromX": .number(w / 2), "fromY": .number(h - 2), "toX": .number(w / 2), "toY": .number(h * 0.55), "pressDuration": .number(0.02), "velocity": .number(700), "holdDuration": .number(0.7)], timeout: 8)
            case "typefocus":
                let text = String((gesture["text"] as? String ?? "").prefix(4000)); guard !text.isEmpty else { return nil }
                _ = try await runner.call("POST", "/wda/keys", ["value": .array(text.map { .string(String($0)) })], timeout: 8 + Double(text.count) / 40)
            case "entree": _ = try await runner.call("POST", "/wda/keys", ["value": .array([.string("\n")])], timeout: 6)
            case "reveil": return "An iPhone can only be turned on by hand."
            default: return nil
            }
            return nil
        } catch {
            return "\(error)".contains("Poki itself is in front") ? "Althaeion is open on the iPhone. Choose Home, then another app." : "The iPhone did not do this. Try again."
        }
    }
}
