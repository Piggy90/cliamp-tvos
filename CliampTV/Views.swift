import SwiftUI

// ── Beginscherm in terminalstijl ─────────────────────────────────────────────
struct HomeTerminalView: View {
    @ObservedObject var player: PlayerEngine
    @Binding var tab: Int
    @FocusState private var focus: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            HStack(alignment: .firstTextBaseline) {
                Text("cliamp@appletv:~$")
                    .font(.system(size: 30, design: .monospaced)).foregroundStyle(Term.dim)
                Text(" ./cliamp --tv")
                    .font(.system(size: 30, design: .monospaced)).foregroundStyle(Term.green)
                Spacer()
                Text("v0.1.2").font(Term.tiny).foregroundStyle(Term.faint)
            }
            Text("┌─ wat wil je horen? ──────────────────────────┐")
                .font(Term.small).foregroundStyle(Term.faint)

            HStack(spacing: 36) {
                menuCard(icon: "dot.radiowaves.left.and.right", title: "RADIO",
                         sub: "streams · live", focusedTag: 0, selectedTab: 0)
                menuCard(icon: "folder", title: "LOKAAL",
                         sub: "bestanden op de Apple TV", focusedTag: 1, selectedTab: 1)
                menuCard(icon: "play.rectangle.on.rectangle", title: "JELLYFIN",
                         sub: "je muziekserver op het lab", focusedTag: 2, selectedTab: 2)
            }

            nowPlayingStrip(player: player, tab: $tab)

            Text("▸ select = openen · tik op NU SPEELT = bediening · menu = terug · muziek speelt door op de achtergrond")
                .font(Term.tiny).foregroundStyle(Term.faint)
            Text("└──────────────────────────────────────────────┘")
                .font(Term.small).foregroundStyle(Term.faint)
            Spacer()
        }
        .padding(72)
        .background(Term.bg)
    }

    private func menuCard(icon: String, title: String, sub: String, focusedTag: Int, selectedTab: Int) -> some View {
        let focused = (focus == focusedTag)
        return Button {
            tab = selectedTab
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: icon).font(.system(size: 44)).foregroundStyle(Term.green)
                Text(title).font(.system(size: 34, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                Text(sub).font(Term.small).foregroundStyle(Term.dim)
                Text(focused ? "▸ selecteer mij" : " ").font(Term.tiny).foregroundStyle(Term.amber)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .termPanel(focused: focused)
        }
        .buttonStyle(.plain)
        .focused($focus, equals: focusedTag)
    }
}

struct nowPlayingStrip: View {
    @ObservedObject var player: PlayerEngine
    @Binding var tab: Int
    var body: some View {
        Group {
            if let t = player.currentTrack {
                HStack(spacing: 24) {
                    Text(player.isPlaying ? "▶" : "❚❚").font(.system(size: 34, design: .monospaced)).foregroundStyle(Term.green)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.title).font(.system(size: 28, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
                        Text("\(t.artist) · \(t.source.rawValue)").font(Term.small).foregroundStyle(Term.dim)
                    }
                    Spacer()
                    Text("\(termTime(player.progress)) / \(termTime(player.duration))")
                        .font(Term.small).foregroundStyle(Term.dim)
                }
                .termPanel()
                .onTapGesture { tab = 3 }
            } else {
                Text("$ niets speelt nog — kies hierboven een bron")
                    .font(Term.small).foregroundStyle(Term.faint)
            }
        }
    }
}

// ── Lijstscherm (radio / lokaal / jellyfin) ──────────────────────────────────
struct TrackListView: View {
    @ObservedObject var player: PlayerEngine
    var title: String
    var prompt: String
    @Binding var tracks: [Track]
    var isLive: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text(title).font(.system(size: 36, weight: .bold, design: .monospaced)).foregroundStyle(Term.green)
                Spacer()
                Text(prompt).font(Term.small).foregroundStyle(Term.dim)
            }
            if tracks.isEmpty {
                Text("$ (leeg) — nog geen nummers gevonden")
                    .font(Term.font).foregroundStyle(Term.faint)
                    .padding(.top, 40)
            } else {
                List {
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { (i, track) in
                        Button {
                            player.play(queue: tracks, at: i)
                            NotificationCenter.default.post(name: .cliampOpenNowPlaying, object: nil)
                        } label: {
                            HStack(spacing: 20) {
                                Text(String(format: "%02d", i + 1)).font(Term.small).foregroundStyle(Term.faint)
                                Image(systemName: track.source.symbool).foregroundStyle(Term.dim)
                                Text(track.title).font(Term.font).foregroundStyle(.white)
                                Text(track.artist).font(Term.small).foregroundStyle(Term.dim)
                                Spacer()
                                if player.currentTrack?.id == track.id {
                                    Text(player.isPlaying ? "▶ speelt" : "❚❚ gepauzeerd")
                                        .font(Term.small).foregroundStyle(Term.amber)
                                } else if let d = track.duration {
                                    Text(termTime(d)).font(Term.small).foregroundStyle(Term.faint)
                                } else if isLive {
                                    Text("LIVE").font(Term.small).foregroundStyle(Term.faint)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Term.panel)
                    }
                }
                .listStyle(.plain)
            }
            Spacer()
        }
        .padding(64)
        .background(Term.bg)
    }
}

// ── Now-playing scherm: groot, rustig, terminal ─────────────────────────────
struct NowPlayingView: View {
    @ObservedObject var player: PlayerEngine
    @Binding var tab: Int
    @FocusState private var focus: Int?

    var body: some View {
        VStack(spacing: 40) {
            if let t = player.currentTrack {
                HStack(spacing: 48) {
                    artwork(t)
                    VStack(alignment: .leading, spacing: 16) {
                        Text("♫ NU SPEELT").font(Term.small).foregroundStyle(Term.amber)
                        Text(t.title).font(.system(size: 54, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        Text(t.artist).font(.system(size: 34, design: .monospaced)).foregroundStyle(Term.dim)
                        Text("\(t.source.rawValue)\(t.album.map { " · " + $0 } ?? "")")
                            .font(Term.small).foregroundStyle(Term.faint)
                        Text(player.isPlaying ? "▶ aan het spelen…" : "❚❚ gepauzeerd")
                            .font(Term.font).foregroundStyle(Term.green)
                    }
                    Spacer()
                }
                progressBar
                transportRow
                Text("▸ select = play/pauze · ◀▶ = vorige/volgende · ↺ = herhaal · Home = muziek speelt door")
                    .font(Term.tiny).foregroundStyle(Term.faint)
            } else {
                Text("$ niets speelt\n\nKies eerst een nummer bij Radio, Lokaal of Jellyfin.")
                    .font(Term.font).foregroundStyle(Term.dim)
                    .multilineTextAlignment(.center)
            }
            Spacer()
        }
        .padding(72)
        .background(Term.bg)
        .onExitCommand { tab = -1 }
    }

    @ViewBuilder private func artwork(_ t: Track) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Term.panel)
                .frame(width: 320, height: 320)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Term.green, lineWidth: 2))
            if let url = t.artworkURL {
                AsyncImage(url: url) { img in
                    img.resizable().scaledToFill()
                } placeholder: {
                    Text("♫").font(.system(size: 110)).foregroundStyle(Term.green)
                }
                .frame(width: 320, height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                Text("♫").font(.system(size: 110)).foregroundStyle(Term.green)
            }
        }
    }

    private var progressBar: some View {
        let frac = player.duration > 0 ? player.progress / player.duration : 0
        return VStack(spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4).fill(Term.faint).frame(height: 10)
                    RoundedRectangle(cornerRadius: 4).fill(Term.green)
                        .frame(width: geo.size.width * CGFloat(min(max(frac, 0), 1)), height: 10)
                }
            }
            .frame(height: 10)
            HStack {
                Text(termTime(player.progress))
                Spacer()
                Text(player.duration > 0 ? termTime(player.duration) : "∞ live")
            }
            .font(Term.small).foregroundStyle(Term.dim)
        }
    }

    private var transportRow: some View {
        HStack(spacing: 36) {
            transportButton(tag: 0, label: "⏮", hint: "vorige") { player.previous() }
            transportButton(tag: 1, label: player.isPlaying ? "❚❚" : "▶", hint: player.isPlaying ? "pauze" : "speel") { player.togglePlayPause() }
            transportButton(tag: 2, label: "⏭", hint: "volgende") { player.next() }
            transportButton(tag: 3, label: player.shuffleOn ? "⇄*" : "⇄", hint: "shuffle") { player.shuffleOn.toggle() }
            transportButton(tag: 4, label: repeatLabel, hint: "herhaal") { player.cycleRepeat() }
        }
    }

    private var repeatLabel: String {
        switch player.repeatMode { case .off: return "↺"; case .all: return "↺*"; case .one: return "↺¹" }
    }

    private func transportButton(tag: Int, label: String, hint: String, action: @escaping () -> Void) -> some View {
        let focused = (focus == tag)
        return Button(action: action) {
            VStack(spacing: 6) {
                Text(label).font(.system(size: 40, design: .monospaced)).foregroundStyle(focused ? .black : Term.green)
                Text(hint).font(Term.tiny).foregroundStyle(focused ? .black : Term.dim)
            }
            .frame(width: 150, height: 120)
            .background(focused ? Term.green : Term.panel)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Term.faint, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .focused($focus, equals: tag)
    }
}
