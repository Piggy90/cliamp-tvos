import Foundation
import AudioToolbox
import Accelerate

// Echte spectrum-meting voor live streams: de audio-tap van AVPlayer
// werkt niet bij streaming, dus halen we dezelfde stream nog een keer
// op, decoderen MP3/AAC naar PCM en rekenen daar de FFT op uit.
// AVPlayer blijft het geluid doen; dit is alleen meten.
// Instelling "spectrumEcht" uit = nep-puls, geen extra data.
@MainActor
final class StreamSpectrum: ObservableObject {
    static let shared = StreamSpectrum()
    static let bandAantal = 24

    @Published private(set) var banden: [Float] = Array(repeating: 0, count: bandAantal)
    private var doelBanden: [Float] = Array(repeating: 0, count: bandAantal)
    private var interpolatieTaak: Task<Void, Never>?
    @Published private(set) var diagnose: String = "nog geen blokken"
    private(set) var buffersGezien = 0
    private(set) var bytesGezien = 0
    private(set) var pakkettenGezien = 0
    private(set) var laatsteStatus: OSStatus = 0
    // Eigen code voor "input nog niet klaar, vraag later opnieuw".
    // Nooit noErr/0 met 0 pakketten teruggeven: AudioConverter leest
    // dat als einde van de stream en levert daarna niets meer.
    static let wachtOpInput: OSStatus = 0x77616974 // 'wait'
    private(set) var wachtStatus: OSStatus = 0
    private(set) var resets = 0
    private var bezigMetAnalyse = false
    @Published var echtAan: Bool = UserDefaults.standard.object(forKey: "cliamp.spectrumEcht") as? Bool ?? true {
        didSet { UserDefaults.standard.set(echtAan, forKey: "cliamp.spectrumEcht") }
    }

    private var taak: Task<Void, Never>?
    private var pulsTaak: Task<Void, Never>?
    private let fftGrootte = 2048
    private var venster: [Float]
    private var fftSetup: FFTSetup?

    init() {
        venster = [Float](repeating: 0, count: fftGrootte)
        vDSP_hann_window(&venster, vDSP_Length(fftGrootte), Int32(vDSP_HANN_NORM))
        fftSetup = vDSP_create_fftsetup(vDSP_Length(log2(Double(fftGrootte))), FFTRadix(kFFTRadix2))
    }

    func start(url: URL) {
        stop()
        if echtAan {
            startInterpolatie()
            taak = Task { [weak self] in
                await self?.meet(url: url)
            }
        } else {
            startPuls()
        }
    }

    // Weergave los van de meting: 30x per seconde naar de doelwaarde glijden.
    private func startInterpolatie() {
        interpolatieTaak?.cancel()
        interpolatieTaak = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                var nieuw = self.banden
                for i in 0..<Self.bandAantal {
                    // Doel zakt langzaam weg als er geen meting meer komt.
                    self.doelBanden[i] *= 0.97
                    let doel = self.doelBanden[i]
                    nieuw[i] = doel > nieuw[i]
                        ? nieuw[i] + (doel - nieuw[i]) * 0.45
                        : nieuw[i] + (doel - nieuw[i]) * 0.18
                }
                self.banden = nieuw
                try? await Task.sleep(nanoseconds: 33_000_000)
            }
        }
    }

    func stop() {
        taak?.cancel(); taak = nil
        pulsTaak?.cancel(); pulsTaak = nil
        interpolatieTaak?.cancel(); interpolatieTaak = nil
        banden = Array(repeating: 0, count: Self.bandAantal)
        doelBanden = Array(repeating: 0, count: Self.bandAantal)
    }

    // Nep-puls voor databesparing: rustige golf, geen extra verbinding.
    private func startPuls() {
        pulsTaak = Task { [weak self] in
            var t: Double = 0
            while !Task.isCancelled {
                guard let self else { return }
                t += 0.18
                for i in 0..<Self.bandAantal {
                    let profiel = 0.7 + 0.3 * cos(Double(i) / Double(Self.bandAantal - 1) * .pi)
                    let v = 0.45 + 0.35 * sin(t + Double(i) * 0.35) + 0.15 * sin(t * 2.7)
                    self.banden[i] = Float(max(0.05, min(0.95, v * profiel)))
                }
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
        }
    }

    // Stream ophalen en decoderen. AudioFileStream parst MP3/AAC,
    // AudioConverter maakt er Float-PCM van voor de FFT.
    private func meet(url: URL) async {
        var request = URLRequest(url: url)
        request.setValue("Cliamp spectrum", forHTTPHeaderField: "User-Agent")
        guard let (bytes, response) = try? await URLSession.shared.bytes(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode)
        else { return }

        let decoder = StreamDecoder(onPakketten: { [weak self] aantal, status in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.pakkettenGezien += Int(aantal)
                self.laatsteStatus = status
                if status == StreamSpectrum.wachtOpInput {
                    self.wachtStatus = status
                    self.resets += 1
                }
                self.diagnose = "pkt \(self.pakkettenGezien) | blk \(self.buffersGezien) | st \(status) | w \(self.wachtStatus) | r \(self.resets)"
            }
        }) { [weak self] samples in
            Task { @MainActor [weak self] in
            guard let self, !self.bezigMetAnalyse else { return }
            self.bezigMetAnalyse = true
            defer { self.bezigMetAnalyse = false }
            self.buffersGezien += 1
            self.analyseer(samples)
            if self.buffersGezien % 30 == 0 {
                self.diagnose = "blokken \(self.buffersGezien) | meting: stream-decoder"
            }
        }
        }
        var buffer = Data()
        buffer.reserveCapacity(4096)
        do {
            for try await byte in bytes {
                if Task.isCancelled { return }
                buffer.append(byte)
                bytesGezien += 1
                if buffer.count >= 4096 {
                    decoder.voer(buffer)
                    buffer.removeAll(keepingCapacity: true)
                    diagnose = "bytes \(bytesGezien) | pkt \(pakkettenGezien) | blk \(buffersGezien) | st \(laatsteStatus)"
                }
            }
        } catch {
            // Stream gestopt of netwerk weg: stil eindigen.
        }
    }

    private func analyseer(_ samples: [Float]) {
        guard let fftSetup, samples.count >= fftGrootte else { return }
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
        let binHz = 44100.0 / Double(fftGrootte)
        var nieuw = [Float](repeating: 0, count: Self.bandAantal)
        for band in 0..<Self.bandAantal {
            let fLaag = 40.0 * pow(16000.0 / 40.0, Double(band) / Double(Self.bandAantal))
            let fHoog = 40.0 * pow(16000.0 / 40.0, Double(band + 1) / Double(Self.bandAantal))
            let binLaag = max(1, Int(fLaag / binHz))
            let binHoog = min(magnitudes.count - 1, max(binLaag + 1, Int(fHoog / binHz)))
            var piek: Float = 0
            for bin in binLaag..<binHoog { piek = max(piek, magnitudes[bin]) }
            let db = 10 * log10(max(piek, 1e-9))
            nieuw[band] = max(0, min(1, (db - 25) / 65))
        }
        for i in 0..<Self.bandAantal {
            doelBanden[i] = max(nieuw[i], doelBanden[i] * 0.82)
        }
    }
}

// MP3/AAC-bytes -> Float-PCM via AudioFileStream + AudioConverter.
final class StreamDecoder {
    private var stream: AudioFileStreamID?
    private var converter: AudioConverterRef?
    private var bronFormaat: AudioStreamBasicDescription?
    private let onSamples: ([Float]) -> Void
    private let onPakketten: (UInt32, OSStatus) -> Void
    private var rest: [Float] = []

    init(onPakketten: @escaping (UInt32, OSStatus) -> Void = { _, _ in },
         onSamples: @escaping ([Float]) -> Void) {
        self.onPakketten = onPakketten
        self.onSamples = onSamples
        let context = Unmanaged.passUnretained(self).toOpaque()
        AudioFileStreamOpen(context, { context, stream, propertyID, _ in
            let decoder = Unmanaged<StreamDecoder>.fromOpaque(context).takeUnretainedValue()
            decoder.eigenschap(stream, propertyID)
        }, { context, inNumberBytes, inNumberPackets, inPackets, packetDescriptions in
            let decoder = Unmanaged<StreamDecoder>.fromOpaque(context).takeUnretainedValue()
            decoder.pakketten(inNumberPackets, bytes: inPackets, beschrijvingen: packetDescriptions, totaalBytes: inNumberBytes)
        }, kAudioFileMP3Type, &stream)
    }

    deinit {
        if let stream { AudioFileStreamClose(stream) }
        if let converter { AudioConverterDispose(converter) }
    }

    func voer(_ data: Data) {
        guard let stream else { return }
        data.withUnsafeBytes { raw in
            AudioFileStreamParseBytes(stream, UInt32(data.count), raw.baseAddress, [])
        }
    }

    private func eigenschap(_ stream: AudioFileStreamID, _ propertyID: AudioFileStreamPropertyID) {
        guard propertyID == kAudioFileStreamProperty_DataFormat else { return }
        var formaat = AudioStreamBasicDescription()
        var grootte = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard AudioFileStreamGetProperty(stream, propertyID, &grootte, &formaat) == noErr else { return }
        bronFormaat = formaat
        var doel = AudioStreamBasicDescription(
            mSampleRate: formaat.mSampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4,
            mFramesPerPacket: 1,
            mBytesPerFrame: 4,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 32,
            mReserved: 0)
        AudioConverterNew(&formaat, &doel, &converter)
    }

    private func pakketten(_ aantal: UInt32, bytes: UnsafeRawPointer,
                           beschrijvingen: UnsafeMutablePointer<AudioStreamPacketDescription>?,
                           totaalBytes: UInt32) {
        guard let converter, let bronFormaat else {
            onPakketten(aantal, -999)
            return
        }
        var context = ConverterContext(bytes: bytes, aantal: aantal, beschrijvingen: beschrijvingen,
                                       totaalBytes: totaalBytes, kanalen: bronFormaat.mChannelsPerFrame)
        var uit = [Float](repeating: 0, count: 8192)
        var uitPakketten = UInt32(uit.count)
        func vulBuffer() -> OSStatus {
            uit.withUnsafeMutableBufferPointer { buf -> OSStatus in
                var bufferList = AudioBufferList(
                    mNumberBuffers: 1,
                    mBuffers: AudioBuffer(mNumberChannels: 1,
                                          mDataByteSize: UInt32(buf.count * 4),
                                          mData: buf.baseAddress))
                return AudioConverterFillComplexBuffer(
                    converter,
                    { _, ioAantal, ioData, outBeschrijvingen, context in
                        let ctx = context!.assumingMemoryBound(to: ConverterContext.self).pointee
                        if ctx.verbruikt {
                            // Geen input meer in dit pakket: eigen wachtcode
                            // teruggeven, zodat de converter later opnieuw
                            // vraagt in plaats van EOF te zien.
                            return StreamSpectrum.wachtOpInput
                        }
                        ioData.pointee.mNumberBuffers = 1
                        ioData.pointee.mBuffers.mData = UnsafeMutableRawPointer(mutating: ctx.bytes)
                        ioData.pointee.mBuffers.mDataByteSize = ctx.totaalBytes
                        ioData.pointee.mBuffers.mNumberChannels = ctx.kanalen
                        outBeschrijvingen?.pointee = ctx.beschrijvingen
                        ioAantal.pointee = ctx.aantal
                        context!.assumingMemoryBound(to: ConverterContext.self).pointee.verbruikt = true
                        return noErr
                    },
                    &context, &uitPakketten, &bufferList, nil)
            }
        }
        var status = vulBuffer()
        if status == StreamSpectrum.wachtOpInput {
            // De wachtcode laat de converter in fouttoestand hangen.
            // Reset hem en bied hetzelfde pakket opnieuw aan.
            AudioConverterReset(converter)
            context.verbruikt = false
            uitPakketten = UInt32(uit.count)
            status = vulBuffer()
        }
        onPakketten(aantal, status)
        guard status == noErr, uitPakketten > 0 else { return }
        _ = bronFormaat
        rest.append(contentsOf: uit.prefix(Int(uitPakketten)))
        while rest.count >= 2048 {
            onSamples(Array(rest.prefix(2048)))
            rest.removeFirst(1024)
        }
    }

    private struct ConverterContext {
        var bytes: UnsafeRawPointer
        var aantal: UInt32
        var beschrijvingen: UnsafeMutablePointer<AudioStreamPacketDescription>?
        var totaalBytes: UInt32
        var kanalen: UInt32
        var verbruikt = false
    }
}
