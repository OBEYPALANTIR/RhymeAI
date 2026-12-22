// Adapted from Libraries.dev VoiceCore (MIT License).
// Source: https://github.com/Jakubantalik/Libraries.dev
// Revision: 9194b0e215390773abbc753da506b35a081ad501
//
// Copyright (c) 2026 Jakub Antalik
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

import Accelerate
import AVFoundation
import Observation
import os

/// Session-respecting stereo meter for `VoicePositionKit`.
///
/// Unlike upstream `VoiceCore.VoiceMeter`, this implementation never mutates
/// `AVAudioSession` (category, options, preferred input, or activation state):
/// the host app's audio-session serial queue owns `AVAudioSession` so voice
/// memo recording keeps its non-mixable category, respects external wired/USB
/// microphones, and is never deactivated on pause or interruption.
@Observable
@MainActor
public final class VoiceMeter {
    public enum MeterError: Error {
        case noInput
    }

    public private(set) var isRunning = false
    public private(set) var isStereo = false

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var sink: AVAudioSinkNode?
    @ObservationIgnored private var configObserver: NSObjectProtocol?
    @ObservationIgnored let left = SampleRing(capacity: 1 << 18)
    @ObservationIgnored let right = SampleRing(capacity: 1 << 18)
    @ObservationIgnored private let analyser = SpectrumAnalyser(fftSize: 1024)
    @ObservationIgnored private var stereoFlag = false
    @ObservationIgnored private var channelSign: Double = 1

    public init() {}

    deinit {
        if let observer = configObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// Opens a read-only stereo `AVAudioEngine` observer when the host app's
    /// active `AVAudioSession` route is already on the built-in microphone with
    /// two channels. Leaves `AVAudioSession` completely untouched; on mono
    /// inputs, Simulator, macOS, or external mics, stays passive (`isStereo == false`).
    public func start(stereo: Bool = true) async throws {
        guard !isRunning else { return }

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        guard stereo,
              session.currentRoute.inputs.first?.portType == .builtInMic
        else {
            isStereo = false
            stereoFlag = false
            isRunning = true
            return
        }

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount >= 2 else {
            isStereo = false
            stereoFlag = false
            isRunning = true
            return
        }

        left.reset(sampleRate: format.sampleRate)
        right.reset(sampleRate: format.sampleRate)
        let l = left, r = right
        let sink = AVAudioSinkNode { _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: bufferList))
            guard let first = buffers.first?.mData else { return noErr }
            let count = Int(frameCount)
            l.write(first.assumingMemoryBound(to: Float.self), count: count)
            if buffers.count > 1, let second = buffers[1].mData {
                r.write(second.assumingMemoryBound(to: Float.self), count: count)
            } else {
                r.write(first.assumingMemoryBound(to: Float.self), count: count)
            }
            return noErr
        }
        engine.attach(sink)
        engine.connect(input, to: sink, format: format)
        try engine.start()

        self.engine = engine
        self.sink = sink
        isStereo = true
        stereoFlag = true
        channelSign = session.inputDataSource?.orientation == .front ? -1 : 1
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                // Route or format changed mid-take (e.g. wired/USB mic connected):
                // tear down our passive observer without touching AVAudioSession.
                self?.tearDownEngine()
            }
        }
        isRunning = true
        #else
        isStereo = false
        stereoFlag = false
        isRunning = true
        #endif
    }

    public func stop() {
        guard isRunning else { return }
        tearDownEngine()
        isRunning = false
    }

    private func tearDownEngine() {
        if let observer = configObserver {
            NotificationCenter.default.removeObserver(observer)
            configObserver = nil
        }
        engine?.stop()
        if let sink { engine?.detach(sink) }
        engine = nil
        sink = nil
        left.clear()
        right.clear()
        isStereo = false
        stereoFlag = false
        channelSign = 1
    }

    public nonisolated func currentRMS() -> Double {
        let (s, _) = left.latest(count: 1024)
        guard !s.isEmpty else { return 0 }
        var rms: Float = 0
        vDSP_rmsqv(s, 1, &rms, vDSP_Length(s.count))
        return Double(rms)
    }

    public func stereoFrame() -> StereoFrame? {
        guard stereoFlag else { return nil }
        let rate = left.sampleRate
        let end = min(left.written, right.written)
        guard rate > 0,
              let l = left.latest(count: analyser.fftSize, endingAt: end),
              let r = right.latest(count: analyser.fftSize, endingAt: end)
        else { return nil }
        var frame = analyser.stereoFrame(left: l, right: r, sampleRate: rate)
        if channelSign < 0 { frame.mirror() }
        return frame
    }
}

final class SampleRing: @unchecked Sendable {
    private var buffer: [Float]
    private var writeIndex = 0
    private var filled = 0
    private var total = 0
    private var rate: Double = 0
    private let lock = OSAllocatedUnfairLock()

    init(capacity: Int) {
        buffer = [Float](repeating: 0, count: capacity)
    }

    var written: Int { lock.withLockUnchecked { total } }
    var sampleRate: Double { lock.withLockUnchecked { rate } }

    func reset(sampleRate: Double) {
        lock.withLockUnchecked {
            writeIndex = 0
            filled = 0
            total = 0
            rate = sampleRate
        }
    }

    func clear() {
        lock.withLockUnchecked {
            writeIndex = 0
            filled = 0
            total = 0
        }
    }

    func latest(count wanted: Int, endingAt end: Int) -> [Float]? {
        lock.withLockUnchecked {
            let after = total - end
            guard wanted > 0, after >= 0, wanted + after <= filled else { return nil }
            let cap = buffer.count
            let start = ((writeIndex - after - wanted) % cap + cap) % cap
            let first = min(wanted, cap - start)
            var out = [Float](repeating: 0, count: wanted)
            buffer.withUnsafeBufferPointer { src in
                out.withUnsafeMutableBufferPointer { dst in
                    dst.baseAddress!.update(from: src.baseAddress! + start, count: first)
                    if wanted > first { (dst.baseAddress! + first).update(from: src.baseAddress!, count: wanted - first) }
                }
            }
            return out
        }
    }

    func write(_ src: UnsafePointer<Float>, count: Int) {
        lock.withLockUnchecked {
            let cap = buffer.count
            var n = min(count, cap)
            var from = src + (count - n)
            buffer.withUnsafeMutableBufferPointer { dst in
                while n > 0 {
                    let run = min(n, cap - writeIndex)
                    (dst.baseAddress! + writeIndex).update(from: from, count: run)
                    writeIndex = (writeIndex + run) % cap
                    from += run
                    n -= run
                }
            }
            filled = min(cap, filled + count)
            total += count
        }
    }

    func latest(count wanted: Int) -> ([Float], Double) {
        lock.withLockUnchecked {
            let n = min(wanted, filled)
            var out = [Float](repeating: 0, count: n)
            guard n > 0 else { return (out, rate) }
            let cap = buffer.count
            let start = ((writeIndex - n) % cap + cap) % cap
            let first = min(n, cap - start)
            buffer.withUnsafeBufferPointer { src in
                out.withUnsafeMutableBufferPointer { dst in
                    dst.baseAddress!.update(from: src.baseAddress! + start, count: first)
                    if n > first { (dst.baseAddress! + first).update(from: src.baseAddress!, count: n - first) }
                }
            }
            return (out, rate)
        }
    }
}
