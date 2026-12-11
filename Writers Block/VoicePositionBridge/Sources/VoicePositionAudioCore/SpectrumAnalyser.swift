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
import Foundation
import os

final class SpectrumAnalyser: @unchecked Sendable {
    let fftSize: Int
    private let log2n: vDSP_Length
    private let setup: FFTSetup
    private let window: [Float]
    private let lock = OSAllocatedUnfairLock()

    init(fftSize: Int) {
        self.fftSize = fftSize
        log2n = vDSP_Length(log2(Double(fftSize)))
        setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
        window = (0..<fftSize).map { n in
            let a = 0.16, a0 = (1 - a) / 2, a1 = 0.5, a2 = a / 2
            let x = 2 * Double.pi * Double(n) / Double(fftSize)
            return Float(a0 - a1 * cos(x) + a2 * cos(2 * x))
        }
    }

    deinit {
        vDSP_destroy_fftsetup(setup)
    }

    private func spectrum(_ samples: [Float]) -> (re: [Float], im: [Float]) {
        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(samples, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))
        let half = fftSize / 2
        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBufferPointer { wp in
                    wp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                split.imagp[0] = 0
            }
        }
        var scale = Float(0.5) / Float(fftSize)
        vDSP_vsmul(real, 1, &scale, &real, 1, vDSP_Length(half))
        vDSP_vsmul(imag, 1, &scale, &imag, 1, vDSP_Length(half))
        return (real, imag)
    }

    func stereoFrame(left: [Float], right: [Float], sampleRate: Double) -> StereoFrame {
        lock.withLockUnchecked {
            let l = spectrum(left), r = spectrum(right)
            let binHz = sampleRate / Double(fftSize)
            let levelBands = StereoBands.level, phaseBands = StereoBands.phase
            var el = 1e-24, er = 1e-24, power = 1e-24, xr = 0.0, xi = 0.0
            var bandL = [Double](repeating: 1e-24, count: levelBands.count - 1), bandR = bandL
            var bandCross = [SIMD2<Double>](repeating: .zero, count: levelBands.count - 1)
            var bandX = [SIMD2<Double>](repeating: .zero, count: phaseBands.count - 1)
            for i in 1..<l.re.count {
                let hz = Double(i) * binHz
                guard hz < max(levelBands.last ?? 0, 6000) else { break }
                let lr = Double(l.re[i]), li = Double(l.im[i]), rr = Double(r.re[i]), ri = Double(r.im[i])
                let pl = lr * lr + li * li, pr = rr * rr + ri * ri
                let x = SIMD2(rr * lr + ri * li, ri * lr - rr * li)
                if hz >= 300 && hz <= 6000 { power += pl + pr }
                if hz >= 1000 && hz < 4000 {
                    el += pl
                    er += pr
                }
                if hz >= 200 && hz < 700 {
                    xr += x.x
                    xi += x.y
                }
                if let b = levelBands.indices.dropLast().last(where: { hz >= levelBands[$0] }), hz < levelBands[b + 1] {
                    bandL[b] += pl
                    bandR[b] += pr
                    bandCross[b] += x
                }
                if let b = phaseBands.indices.dropLast().last(where: { hz >= phaseBands[$0] }), hz < phaseBands[b + 1] {
                    bandX[b] += x
                }
            }
            var features = zip(bandR, bandL).map { 10 * log10($0 / $1) }
            for x in bandX {
                let m = (x * x).sum().squareRoot() + 1e-24
                features += [x.x / m, x.y / m]
            }
            return StereoFrame(
                cues: DirectionCues(level: 10 * log10(er / el), phase: atan2(xi, xr) * 180 / .pi),
                features: features,
                power: 10 * log10(power),
                bandPower: bandL.indices.map { 10 * log10(bandL[$0] + bandR[$0]) },
                coherence: bandL.indices.map { min(1, (bandCross[$0] * bandCross[$0]).sum().squareRoot() / (bandL[$0] * bandR[$0]).squareRoot()) }
            )
        }
    }
}
