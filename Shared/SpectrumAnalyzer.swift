import AVFoundation
import Accelerate
import MediaToolbox

// Echt spectrum via MTAudioProcessingTap + FFT (Accelerate/vDSP).
// De tap hangt aan het AVPlayerItem; per buffer rekenen we 24
// logaritmische frequentiebanden uit en publiceren die op de main actor.
@MainActor
final class SpectrumAnalyzer: ObservableObject {
    static let shared = SpectrumAnalyzer()
    static let bandAantal = 24

    @Published private(set) var banden: [Float] = Array(repeating: 0, count: bandAantal)
    @Published private(set) var niveau: Float = 0
    /// Diagnostiek: aantal buffers dat de tap heeft gezien + laatste formaat.
    /// Alleen voor meten op het toestel; mag weg zodra het spectrum loopt.
    @Published private(set) var diagnose: String = "nog geen buffers"

    private var tap: MTAudioProcessingTap?
    // Formaat van de tap-audio, gezet in de prepare-callback.
    nonisolated(unsafe) var formaat: AudioStreamBasicDescription?
    nonisolated(unsafe) var buffersGezien = 0
    private let fftGrootte = 2048
    private var venster: [Float]
    private var fftSetup: FFTSetup?

    init() {
        venster = [Float](repeating: 0, count: fftGrootte)
        vDSP_hann_window(&venster, vDSP_Length(fftGrootte), Int32(vDSP_HANN_NORM))
        fftSetup = vDSP_create_fftsetup(vDSP_Length(log2(Double(fftGrootte))), FFTRadix(kFFTRadix2))
    }

    /// Hang de tap aan dit item. Aanroepen vóór replaceCurrentItem.
    func koppel(aan item: AVPlayerItem) {
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: Unmanaged.passUnretained(self).toOpaque(),
            init: { _, clientInfo, tapStorageOut in tapStorageOut.pointee = clientInfo },
            finalize: { _ in },
            prepare: { tap, _, processingFormat in
                let analyzer = Unmanaged<SpectrumAnalyzer>.fromOpaque(
                    MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                analyzer.formaat = processingFormat.pointee
            },
            unprepare: { _ in },
            process: { tap, numberFrames, _, bufferListInOut, numberFramesOut, _ in
                // Audio ongemoeid doorgeven; alleen meekijken.
                MTAudioProcessingTapGetSourceAudio(
                    tap, numberFrames, bufferListInOut, nil, nil, numberFramesOut)
                let analyzer = Unmanaged<SpectrumAnalyzer>.fromOpaque(
                    MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                analyzer.verwerk(bufferListInOut, frames: Int(numberFrames))
            })
        var nieuweTap: MTAudioProcessingTap?
        let status = MTAudioProcessingTapCreate(
            kCFAllocatorDefault, &callbacks,
            kMTAudioProcessingTapCreationFlag_PostEffects, &nieuweTap)
        guard status == noErr, let nieuweTap else { return }
        tap = nieuweTap

        // De tap moet aan de echte audiotrack hangen; die is pas bekend
        // als de asset geladen is. Zonder track doet de tap niets.
        Task { @MainActor in
            // Bij live streams is de audiotrack niet meteen bekend;
            // blijf proberen tot hij er is (max ~10 seconden).
            for _ in 0..<20 {
                if let audioTrack = try? await item.asset.loadTracks(withMediaType: .audio).first {
                    let params = AVMutableAudioMixInputParameters(track: audioTrack)
                    params.audioTapProcessor = nieuweTap
                    let mix = AVMutableAudioMix()
                    mix.inputParameters = [params]
                    item.audioMix = mix
                    return
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }

    func stop() {
        banden = Array(repeating: 0, count: Self.bandAantal)
        niveau = 0
    }

    // Draait op de audio-thread: alleen rekenen, daarna naar main.
    nonisolated private func verwerk(_ bufferList: UnsafeMutablePointer<AudioBufferList>, frames: Int) {
        buffersGezien += 1
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        guard let eerste = buffers.first, eerste.mData != nil else { return }
        let aantal = min(frames, 2048)
        var mono = [Float](repeating: 0, count: 2048)
        let isFloat = (formaat?.mFormatFlags ?? 0) & kAudioFormatFlagIsFloat != 0
        let bits = formaat?.mBitsPerChannel ?? 32
        // Planar: één buffer per kanaal. Interleaved: één buffer, kanalen erin.
        if buffers.count > 1 {
            for buffer in buffers {
                guard let data = buffer.mData else { continue }
                for i in 0..<aantal {
                    mono[i] += leesSample(data, index: i, isFloat: isFloat, bits: bits)
                        / Float(buffers.count)
                }
            }
        } else {
            let kanalen = max(1, Int(eerste.mNumberChannels))
            guard let data = eerste.mData else { return }
            for i in 0..<aantal {
                var som: Float = 0
                for k in 0..<kanalen {
                    som += leesSample(data, index: i * kanalen + k, isFloat: isFloat, bits: bits)
                }
                mono[i] = som / Float(kanalen)
            }
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.analyseer(mono)
            // Elke ~30e callback de diagnostiek bijwerken (geen hoofdstroom).
            if self.buffersGezien % 30 == 0 {
                let f = self.formaat
                self.diagnose = "buffers \(self.buffersGezien) | "
                    + "formaat: \(f?.mBitsPerChannel ?? 0)bit \(f.map { ($0.mFormatFlags & kAudioFormatFlagIsFloat) != 0 ? "float" : "int" } ?? "?") \(f?.mChannelsPerFrame ?? 0)ch \(f.map { String($0.mSampleRate) } ?? "?")Hz"
            }
        }
    }

    nonisolated private func leesSample(_ data: UnsafeMutableRawPointer, index: Int,
                                        isFloat: Bool, bits: UInt32) -> Float {
        if isFloat {
            return data.assumingMemoryBound(to: Float.self)[index]
        }
        if bits == 16 {
            return Float(data.assumingMemoryBound(to: Int16.self)[index]) / 32768
        }
        if bits == 32 {
            return Float(data.assumingMemoryBound(to: Int32.self)[index]) / 2147483648
        }
        return 0
    }

    private func analyseer(_ samples: [Float]) {
        guard let fftSetup else { return }
        var gewindowd = [Float](repeating: 0, count: fftGrootte)
        vDSP_vmul(samples, 1, venster, 1, &gewindowd, 1, vDSP_Length(fftGrootte))

        var real = [Float](repeating: 0, count: fftGrootte / 2)
        var imag = [Float](repeating: 0, count: fftGrootte / 2)
        var split = DSPSplitComplex(realp: &real, imagp: &imag)
        gewindowd.withUnsafeBufferPointer { buf in
            buf.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: fftGrootte / 2) { complex in
                vDSP_ctoz(complex, 2, &split, 1, vDSP_Length(fftGrootte / 2))
            }
        }
        vDSP_fft_zrip(fftSetup, &split, 1, vDSP_Length(log2(Double(fftGrootte))), FFTDirection(FFT_FORWARD))

        var magnitudes = [Float](repeating: 0, count: fftGrootte / 2)
        vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(fftGrootte / 2))

        // Logaritmische banden van ~40 Hz tot ~16 kHz (44,1 kHz aangenomen).
        let binHz = 44100.0 / Double(fftGrootte)
        var nieuw = [Float](repeating: 0, count: Self.bandAantal)
        for band in 0..<Self.bandAantal {
            let fLaag = 40.0 * pow(16000.0 / 40.0, Double(band) / Double(Self.bandAantal))
            let fHoog = 40.0 * pow(16000.0 / 40.0, Double(band + 1) / Double(Self.bandAantal))
            let binLaag = max(1, Int(fLaag / binHz))
            let binHoog = min(magnitudes.count - 1, max(binLaag + 1, Int(fHoog / binHz)))
            var piek: Float = 0
            for bin in binLaag..<binHoog { piek = max(piek, magnitudes[bin]) }
            // Naar dB en normaliseren naar 0...1.
            let db = 10 * log10(max(piek, 1e-9))
            nieuw[band] = max(0, min(1, (db + 60) / 55))
        }
        // Zachte val: banden zakken rustig in plaats van te flikkeren.
        for i in 0..<Self.bandAantal {
            banden[i] = max(nieuw[i], banden[i] * 0.82)
        }
        niveau = banden.max() ?? 0
        // De engine-view leest nog player.audioLevel als globale gate;
        // werk die mee zodat pauze/stop de meter ook echt leeg maakt.
        PlayerEngine.shared.audioLevel = niveau
    }
}
