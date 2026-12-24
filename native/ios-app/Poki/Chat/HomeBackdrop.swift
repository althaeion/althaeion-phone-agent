import AVFoundation
import SwiftUI
import UIKit

/// The ground behind the chat, as Althaeion draws it on the computer and in the phone page (24/12): on
/// the home page the slow ribbon of coral, ochre and green; in the conversation and in Settings a plain
/// page, white in light and #191919 in dark, so nothing is coloured behind words that are read.
///
/// The ribbon is the phone page's own film (`HomeRibbon.mp4`, 30 seconds, no sound track), over the
/// launch screen's picture, which is the film's first frame: the launch screen, the picture and the film
/// follow one another without a jump. The film stands still with Reduce Motion or Low Power Mode on or
/// the phone running hot, while a message is being written, and whenever the page is not in front.
struct HomeBackdrop: View {
    /// The home page is in front.
    var home: Bool
    /// Poki is at work in the conversation. The page stays plain: the task card says it.
    var working: Bool
    /// The picture alone, never the film (the start flow, the launch picture's test).
    var frozen = false
    /// Pauses the film during high-priority interactions such as typing or keyboard animations.
    var paused = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.coveredByDrawer) private var covered
    /// False while another page is pushed over this one.
    @State private var shown = false

    var body: some View {
        let still = reduceMotion || paused || DeviceStrain.shared.resting || PerfSwitch.on(.backdropStill)
        let seen = shown && scenePhase == .active && !covered
        ZStack {
            Tint.page
            ZStack {
                if let picture = RibbonPicture.first { Image(uiImage: picture).resizable() }
                if !frozen { RibbonFilm(moving: home && seen && !still) }
                if scheme == .dark { Color.black.opacity(RibbonPicture.darkShade) }
            }
            .opacity(home ? 1 : 0)
            .animation(HomeMotion.ground(reduceMotion), value: home)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onAppear { shown = true }
        .onDisappear { shown = false }
    }
}

/// The film's first frame: the launch screen's own picture, a loose file `make-assets.sh` puts in
/// Poki/LaunchImages.
@MainActor
enum RibbonPicture {
    static let first: UIImage? = Bundle.main.url(forResource: "LaunchBackdrop", withExtension: "png")
        .flatMap { UIImage(contentsOfFile: $0.path) }
    /// How much darker the ribbon is in Dark Mode. LaunchBackdropDark.png is the picture under this shade.
    static let darkShade = 0.12
}

/// The ribbon's film, without sound and without an end. It never keeps the screen awake and never goes
/// to another screen, and it has no sound track, so it leaves the audio session (the talk) alone.
private struct RibbonFilm: UIViewRepresentable {
    var moving: Bool

    func makeUIView(context: Context) -> FilmView { FilmView(frame: .zero) }
    func updateUIView(_ view: FilmView, context: Context) { view.moving = moving }
    static func dismantleUIView(_ view: FilmView, coordinator: ()) { view.stop() }

    final class FilmView: UIView {
        private let player = AVQueuePlayer()
        private var looper: AVPlayerLooper?

        override class var layerClass: AnyClass { AVPlayerLayer.self }

        var moving = false {
            didSet {
                guard moving != oldValue else { return }
                if moving { play() } else { player.pause() }
            }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            player.isMuted = true
            player.allowsExternalPlayback = false
            player.preventsDisplaySleepDuringVideoPlayback = false
            if let film = layer as? AVPlayerLayer {
                film.player = player
                // As the launch storyboard stretches the picture (scaleToFill).
                film.videoGravity = .resize
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        private func play() {
            if looper == nil {
                guard let file = Bundle.main.url(forResource: "HomeRibbon", withExtension: "mp4") else { return }
                looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: file))
            }
            player.play()
        }

        func stop() {
            player.pause()
            looper?.disableLooping()
            looper = nil
            player.removeAllItems()
        }
    }
}

/// `-pokiLaunchBackdrop YES` draws the home page's ground at rest, in light and in dark, on an iPhone 16 Pro's page at
/// one pixel a point, to Caches/LaunchBackdrop.png and Caches/LaunchBackdropDark.png and quits. Debug builds only.
enum LaunchBackdropRender {
    #if DEBUG
    @MainActor static func writeIfAsked() {
        guard UserDefaults.standard.bool(forKey: "pokiLaunchBackdrop") else { return }
        guard let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { exit(1) }
        for (scheme, name) in [(ColorScheme.light, "LaunchBackdrop.png"), (.dark, "LaunchBackdropDark.png")] {
            let renderer = ImageRenderer(content: HomeBackdrop(home: true, working: false, frozen: true)
                .environment(\.colorScheme, scheme)
                .frame(width: 402, height: 874))
            renderer.scale = 1
            renderer.isOpaque = true
            guard let data = renderer.uiImage?.pngData() else { exit(1) }
            try? data.write(to: folder.appendingPathComponent(name), options: .atomic)
        }
        exit(0)
    }
    #endif
}
