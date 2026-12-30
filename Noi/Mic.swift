import AVFoundation

struct MicDevice: Hashable, Identifiable {
    let id: String
    let name: String

    static func connected() -> [MicDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified)
            .devices.map { MicDevice(id: $0.uniqueID, name: $0.localizedName) }
    }
}

/// Microphone audio as 16 kHz mono. Session work runs on `queue`: starting it can block for a while.
final class Mic: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    typealias Handler = @Sendable (_ samples: [Float], _ level: Float) -> Void

    private let queue = DispatchQueue(label: "noi.mic", qos: .userInteractive)
    private let audioQueue = DispatchQueue(label: "noi.mic.audio", qos: .userInteractive)
    private var session: AVCaptureSession?
    // audioQueue only
    private var onAudio: Handler?
    private var live = false

    /// `device`: nil, or one that is not connected, means the system's input.
    func start(device: String?, onAudio: @escaping Handler, onFailure: @escaping @Sendable () -> Void) {
        queue.async {
            #if DEBUG
            if let path = Self.feedPath { return self.feed(path, onAudio) }
            #endif
            self.session?.stopRunning()
            let session = AVCaptureSession()
            let output = AVCaptureAudioDataOutput()
            guard let mic = device.flatMap(AVCaptureDevice.init(uniqueID:)) ?? .default(for: .audio),
                  let input = try? AVCaptureDeviceInput(device: mic),
                  session.canAddInput(input), session.canAddOutput(output) else { return onFailure() }
            output.audioSettings = [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
            ]
            self.audioQueue.sync {
                self.onAudio = onAudio
                self.live = false
            }
            output.setSampleBufferDelegate(self, queue: self.audioQueue)
            session.addInput(input)
            session.addOutput(output)
            session.startRunning()
            guard session.isRunning else { return onFailure() }
            self.session = session
        }
    }

    func stop() async {
        await withCheckedContinuation { done in
            queue.async {
                self.session?.stopRunning()
                self.session = nil
                self.audioQueue.sync { self.onAudio = nil } // after the buffers already queued
                done.resume()
            }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let onAudio, let block = buffer.dataBuffer else { return }
        var samples = [Float](repeating: 0, count: block.dataLength / MemoryLayout<Float>.size)
        guard !samples.isEmpty, samples.withUnsafeMutableBytes({
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!)
        }) == noErr else { return }
        // a Bluetooth headset sends pure zeros for a second or two while it switches its microphone on
        live = live || samples.contains { $0 != 0 }
        if live { onAudio(samples, Self.level(samples)) }
    }

    /// Loudness from 0 (-50 dB) to 1 (0 dB).
    private static func level(_ x: [Float]) -> Float {
        let rms = sqrt(x.reduce(0) { $0 + $1 * $1 } / Float(max(x.count, 1)))
        return min(max((20 * log10(max(rms, 1e-6)) + 50) / 50, 0), 1)
    }

    #if DEBUG
    static let feedPath = ProcessInfo.processInfo.environment["NOI_FEED"]

    /// NOI_FEED=<16 kHz mono file>: plays the file in real time in place of the microphone, for checks without speaking.
    private func feed(_ path: String, _ onAudio: @escaping Handler) {
        guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path)), file.processingFormat.sampleRate == 16_000,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 800)
        else { return print("NOI_FEED: need a 16 kHz file: \(path)") }
        while file.framePosition < file.length, (try? file.read(into: buffer)) != nil, buffer.frameLength > 0 {
            let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
            onAudio(samples, Self.level(samples))
            Thread.sleep(forTimeInterval: 0.05)
        }
    }
    #endif
}
