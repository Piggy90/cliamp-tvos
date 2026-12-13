import Foundation
import AVFoundation

// De speler zelf: wachtrij, vorige/volgende, shuffle/repeat, volume.
// AVPlayer speelt http-streams (radio/Jellyfin) en lokale bestanden.
@MainActor
final class PlayerEngine: ObservableObject {
    @Published var queue: [Track] = []
    @Published var currentIndex: Int = -1
    @Published var isPlaying: Bool = false
    @Published var progress: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var volumeDB: Double = 0
    @Published var shuffleOn: Bool = false
    @Published var repeatMode: RepeatMode = .off

    enum RepeatMode: String { case off, all, one }

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: Any?

    var currentTrack: Track? {
        guard currentIndex >= 0 && currentIndex < queue.count else { return nil }
        return queue[currentIndex]
    }

    var canGoNext: Bool { !queue.isEmpty }
    var canGoPrevious: Bool { currentIndex >= 0 && progress > 3 }

    init() {
        if let obs = timeObserver { player.removeTimeObserver(obs) }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.progress = self.player.currentTime().seconds.isFinite ? self.player.currentTime().seconds : 0
                if let item = self.player.currentItem {
                    let d = item.duration.seconds
                    self.duration = d.isFinite ? d : 0
                }
            }
        }
        player.volume = 1.0
    }

    func play(queue tracks: [Track], at index: Int = 0) {
        guard !tracks.isEmpty else { return }
        queue = tracks
        currentIndex = max(0, min(index, tracks.count - 1))
        loadCurrent(autoplay: true, keepProgress: false)
    }

    func loadCurrent(autoplay: Bool, keepProgress: Bool = true) {
        guard let track = currentTrack else { return }
        let item = AVPlayerItem(url: track.streamURL)
        player.replaceCurrentItem(with: item)
        // Koppel meteen aan de nieuwe item-lengte.
        duration = track.duration ?? 0
        progress = keepProgress ? progress : 0
        if autoplay { player.play(); isPlaying = true } else { isPlaying = false }
        observeItemEnd(item)
    }

    private func observeItemEnd(_ item: AVPlayerItem) {
        if let obs = endObserver { NotificationCenter.default.removeObserver(obs) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleTrackEnded() }
        }
    }

    func togglePlayPause() {
        if player.timeControlStatus == .playing {
            player.pause(); isPlaying = false
        } else {
            player.play(); isPlaying = true
        }
    }

    func pause() { player.pause(); isPlaying = false }
    func resume() { player.play(); isPlaying = true }

    func next() {
        guard !queue.isEmpty else { return }
        if shuffleOn {
            var nxt = Int.random(in: queue.indices)
            if queue.count > 1 && nxt == currentIndex { nxt = (nxt + 1) % queue.count }
            currentIndex = nxt
        } else if currentIndex + 1 < queue.count {
            currentIndex += 1
        } else if repeatMode == .all {
            currentIndex = 0
        } else {
            handleTrackEnded()
            return
        }
        loadCurrent(autoplay: true, keepProgress: false)
    }

    func previous() {
        if progress > 3 {
            player.seek(to: CMTime(seconds: 0, preferredTimescale: 600))
            progress = 0
            return
        }
        guard currentIndex > 0 else {
            player.seek(to: CMTime(seconds: 0, preferredTimescale: 600)); progress = 0; return
        }
        currentIndex -= 1
        loadCurrent(autoplay: true, keepProgress: false)
    }

    func seek(to seconds: TimeInterval) {
        progress = max(0, min(seconds, duration > 0 ? duration : seconds))
        player.seek(to: CMTime(seconds: progress, preferredTimescale: 600))
    }

    func cycleRepeat() {
        repeatMode = repeatMode == .off ? .all : (repeatMode == .all ? .one : .off)
    }

    func setVolume(_ db: Double) {
        volumeDB = db
        // 0 dB = volle schaal; negatief verzwakt. AVPlayer-volume is lineair 0...1.
        player.volume = Float(pow(10.0, db / 20.0))
    }

    private func handleTrackEnded() {
        if repeatMode == .one {
            player.seek(to: CMTime.zero); player.play(); isPlaying = true; progress = 0
            return
        }
        if currentIndex + 1 < queue.count {
            next()
        } else if repeatMode == .all && !queue.isEmpty {
            currentIndex = 0
            loadCurrent(autoplay: true, keepProgress: false)
        } else {
            isPlaying = false
        }
    }
}
