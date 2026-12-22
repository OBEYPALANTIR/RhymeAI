/*
 * Port of `voice-glow` / `VoiceGlowKit` from Libraries.dev
 * (https://github.com/Jakubantalik/Libraries.dev @ 9194b0e215390773abbc753da506b35a081ad501).
 *
 * MIT License
 *
 * Copyright (c) 2026 Jakub Antalik
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */
package com.rhymeai.app.ui.motion

import android.graphics.BlurMaskFilter
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import kotlinx.coroutines.delay
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.round
import kotlin.math.sin
import kotlin.math.sqrt

// Libraries.dev Studio Voice tune shared with RecordingVoiceGlow on Apple.
internal val RecordingVoiceBeamOptions = VoiceBeamOptions(
    type = VoiceBeamType.PILL,
    attack = 0.12,
    release = 0.45,
    scale = 1.0,
    reach = 1.2,
    spread = 1.5,
    flow = 120.0,
    bend = 8.0
)

// Keep the saturated spectrum on pale frost, with the light pill's opacity and band.
internal val LightRecordingVoiceBeamOptions = RecordingVoiceBeamOptions.copy(
    strength = 0.8, bandStrength = 2.0
)

/** Host presets from Libraries.dev `voice-glow` (`VoiceGlowType`); `mobile` is not ported. */
internal enum class VoiceBeamType { STANDARD, PILL }

internal data class VoiceBeamColor(val r: Double, val g: Double, val b: Double)

internal data class VoiceBeamLobe(val x: Double, val w: Double, val h: Double, val band: Int)

internal data class VoiceBeamOptions(
    val type: VoiceBeamType = VoiceBeamType.STANDARD,
    val sensitivity: Double = 3.1,
    val threshold: Double = 0.015,
    val attack: Double = 0.325,
    val release: Double = 0.86,
    val idle: Double? = null,
    val breatheDuration: Double = 5.2,
    val bands: Boolean = true,
    val scale: Double? = null,
    val reach: Double? = null,
    val spread: Double? = null,
    val flow: Double? = null,
    val bend: Double? = null,
    val bandStrength: Double? = null,
    val bandWidth: Double? = null,
    val brightness: Double? = null,
    val saturation: Double? = null,
    val strength: Double? = null,
    val hueRange: Double? = null,
    val hueDuration: Double? = null
)

internal data class VoiceBeamThemePreset(
    val strokeOpacity: Double,
    val innerOpacity: Double,
    val bloomOpacity: Double,
    val innerShadowColor: VoiceBeamColor,
    val innerShadowAlpha: Double,
    val saturation: Double,
    val brightness: Double,
    val hueRange: Double,
    val hueDuration: Double,
    val hueBase: Double,
    val strength: Double
)

internal data class VoiceBeamBandColors(
    val core: VoiceBeamColor,
    val above: VoiceBeamColor,
    val mid: VoiceBeamColor,
    val below: VoiceBeamColor
)

internal data class VoiceBeamGeometry(
    val scale: Double = 1.0,
    val glowSize: Double = 1.0,
    val strokeOpacity: Double = 1.0,
    val innerOpacity: Double = 1.0,
    val bloomOpacity: Double = 1.0,
    val idle: Double = 0.18,
    val reach: Double = 1.2,
    val spread: Double = 1.05,
    val flow: Double = 48.0,
    val bend: Double = 60.0,
    val bandStrength: Double = 1.55,
    val bandWidth: Double = 2.15,
    val bandPosition: Double = 0.35,
    val bandCurve: Double = 1.75,
    val bandSpread: Double = 0.87,
    val bandSkew: Double = 0.12,
    val bandOffset: Double = -27.0,
    val bandTail: Double = 0.59,
    val bandTailPosition: Double = 0.67,
    val bandTailCurve: Double = 2.4,
    val bandTailOverflow: Double = 15.0,
    val bandAberration: Double = 0.89,
    val glowWidth: Double = 0.65,
    val glowHeight: Double = 1.25,
    val lobeSpacing: Double = 0.85,
    val rangeWidth: Double = 0.75,
    val rangeHeight: Double = 1.0,
    val softness: Double = 1.07,
    val coreSize: Double = 1.0,
    val coreLight: Double = 0.0,
    val coreLightWidth: Double = 1.0,
    val coreLightHeight: Double = 1.0,
    val strokeScale: Double = 1.0,
    val innerScale: Double = 1.0,
    val innerHeight: Double = 1.0,
    val bloomScale: Double = 1.0,
    val bloomHeight: Double = 1.0,
    val brightness: Double? = null,
    val saturation: Double? = null,
    val strength: Double? = null
)

internal object VoiceBeamStyle {
    val lobes: List<VoiceBeamLobe> = listOf(
        VoiceBeamLobe(x = 0.0, w = 74.0, h = 46.0, band = 0),
        VoiceBeamLobe(x = -36.0, w = 54.0, h = 40.0, band = 1),
        VoiceBeamLobe(x = 36.0, w = 54.0, h = 40.0, band = 1),
        VoiceBeamLobe(x = -72.0, w = 48.0, h = 32.0, band = 2),
        VoiceBeamLobe(x = 72.0, w = 48.0, h = 32.0, band = 2),
        VoiceBeamLobe(x = -108.0, w = 42.0, h = 26.0, band = 1),
        VoiceBeamLobe(x = 108.0, w = 42.0, h = 26.0, band = 1)
    )

    const val LOBE_SPACING = 36.0
    val LOBE_SPAN: Double = LOBE_SPACING * lobes.size
    const val CEILING_HALF_WIDTH = 170.0
    const val CEILING_HEIGHT = 64.0
    const val BORDER_WIDTH = 1.0

    private val darkTheme = VoiceBeamThemePreset(
        strokeOpacity = 1.16,
        innerOpacity = 0.47,
        bloomOpacity = 0.89,
        innerShadowColor = VoiceBeamColor(255.0, 255.0, 255.0),
        innerShadowAlpha = 0.1,
        saturation = 1.2,
        brightness = 1.1,
        hueRange = 24.0,
        hueDuration = 12.0,
        hueBase = 0.0,
        strength = 1.0
    )

    private val lightTheme = VoiceBeamThemePreset(
        strokeOpacity = 1.2,
        innerOpacity = 0.85,
        bloomOpacity = 0.5,
        innerShadowColor = VoiceBeamColor(0.0, 0.0, 0.0),
        innerShadowAlpha = 0.08,
        saturation = 1.6,
        brightness = 0.95,
        hueRange = 40.0,
        hueDuration = 8.5,
        hueBase = 5.0,
        strength = 0.8
    )

    fun themePreset(dark: Boolean): VoiceBeamThemePreset = if (dark) darkTheme else lightTheme

    private val darkBandColors = VoiceBeamBandColors(
        core = VoiceBeamColor(255.0, 255.0, 255.0),
        above = VoiceBeamColor(255.0, 70.0, 80.0),
        mid = VoiceBeamColor(90.0, 255.0, 150.0),
        below = VoiceBeamColor(80.0, 140.0, 255.0)
    )

    private val lightBandColors = VoiceBeamBandColors(
        core = VoiceBeamColor(197.0, 139.0, 255.0),
        above = VoiceBeamColor(255.0, 122.0, 182.0),
        mid = VoiceBeamColor(126.0, 196.0, 255.0),
        below = VoiceBeamColor(45.0, 255.0, 171.0)
    )

    fun bandColors(dark: Boolean): VoiceBeamBandColors = if (dark) darkBandColors else lightBandColors

    private val colorfulDark = listOf(
        VoiceBeamColor(255.0, 70.0, 120.0),
        VoiceBeamColor(60.0, 190.0, 255.0),
        VoiceBeamColor(175.0, 70.0, 255.0),
        VoiceBeamColor(60.0, 220.0, 130.0),
        VoiceBeamColor(255.0, 150.0, 40.0),
        VoiceBeamColor(90.0, 100.0, 255.0),
        VoiceBeamColor(40.0, 200.0, 190.0)
    )

    private val colorfulLight = listOf(
        VoiceBeamColor(255.0, 201.0, 21.0),
        VoiceBeamColor(126.0, 196.0, 255.0),
        VoiceBeamColor(180.0, 40.0, 230.0),
        VoiceBeamColor(235.0, 100.0, 160.0),
        VoiceBeamColor(255.0, 176.0, 122.0),
        VoiceBeamColor(154.0, 160.0, 255.0),
        VoiceBeamColor(127.0, 217.0, 238.0)
    )

    fun colorfulPalette(dark: Boolean): List<VoiceBeamColor> = if (dark) colorfulDark else colorfulLight

    fun resolveGeometry(type: VoiceBeamType, dark: Boolean): VoiceBeamGeometry = when (type) {
        VoiceBeamType.STANDARD -> resolveStandardGeometry(dark)
        VoiceBeamType.PILL -> resolvePillGeometry(dark)
    }

    /** `VoiceGeometry.resolve(.pill, dark:)` from VoiceGlowKit, value for value. */
    fun resolvePillGeometry(dark: Boolean): VoiceBeamGeometry = VoiceBeamGeometry(
        coreLight = if (dark) 0.0 else 1.8,
        scale = 0.45,
        glowSize = 0.95,
        strokeOpacity = 1.2,
        innerOpacity = 0.85,
        reach = 1.35,
        spread = 1.1,
        flow = 0.0,
        bend = 23.0,
        bandStrength = if (dark) 1.55 else 2.0,
        bandWidth = 1.85,
        bandCurve = 1.95,
        bandSpread = 0.38,
        bandOffset = -16.0,
        bandTail = 0.0,
        glowWidth = 0.65,
        glowHeight = 0.95,
        lobeSpacing = 0.45,
        rangeWidth = 0.8,
        rangeHeight = 0.7,
        softness = 0.88,
        coreSize = 0.25,
        strokeScale = 1.25,
        innerScale = 0.95,
        bloomScale = 1.05,
        bloomHeight = 2.25,
        brightness = if (dark) 1.35 else null,
        saturation = if (dark) 1.5 else null
    )

    fun resolveStandardGeometry(dark: Boolean): VoiceBeamGeometry =
        if (dark) {
            VoiceBeamGeometry(brightness = 1.15)
        } else {
            VoiceBeamGeometry(
                reach = 1.8,
                spread = 0.8,
                coreLight = 1.8,
                bandStrength = 1.7
            )
        }
}

internal object VoiceBeamColorMatrix {
    fun composed(hueDegrees: Double, brightness: Double, saturation: Double): DoubleArray {
        val rad = hueDegrees * PI / 180.0
        val c = cos(rad)
        val s = sin(rad)
        val hue = doubleArrayOf(
            (0.213 + c * 0.787 - s * 0.213) * brightness,
            (0.715 - c * 0.715 - s * 0.715) * brightness,
            (0.072 - c * 0.072 + s * 0.928) * brightness,
            (0.213 - c * 0.213 + s * 0.143) * brightness,
            (0.715 + c * 0.285 + s * 0.140) * brightness,
            (0.072 - c * 0.072 - s * 0.283) * brightness,
            (0.213 - c * 0.213 - s * 0.787) * brightness,
            (0.715 - c * 0.715 + s * 0.715) * brightness,
            (0.072 + c * 0.928 + s * 0.072) * brightness
        )
        val sat = doubleArrayOf(
            0.213 + 0.787 * saturation, 0.715 - 0.715 * saturation, 0.072 - 0.072 * saturation,
            0.213 - 0.213 * saturation, 0.715 + 0.285 * saturation, 0.072 - 0.072 * saturation,
            0.213 - 0.213 * saturation, 0.715 - 0.715 * saturation, 0.072 + 0.928 * saturation
        )
        val out = DoubleArray(9)
        for (row in 0 until 3) {
            for (col in 0 until 3) {
                var sum = 0.0
                for (k in 0 until 3) {
                    sum += sat[row * 3 + k] * hue[k * 3 + col]
                }
                out[row * 3 + col] = sum
            }
        }
        return out
    }

    fun apply(matrix: DoubleArray, color: VoiceBeamColor): FloatArray {
        val r = color.r / 255.0
        val g = color.g / 255.0
        val b = color.b / 255.0
        return floatArrayOf(
            (matrix[0] * r + matrix[1] * g + matrix[2] * b).coerceIn(0.0, 1.0).toFloat(),
            (matrix[3] * r + matrix[4] * g + matrix[5] * b).coerceIn(0.0, 1.0).toFloat(),
            (matrix[6] * r + matrix[7] * g + matrix[8] * b).coerceIn(0.0, 1.0).toFloat()
        )
    }
}

internal class VoiceBeamConfig(
    val options: VoiceBeamOptions,
    val dark: Boolean,
    val cornerRadiusDp: Double,
    val reducedMotion: Boolean
) {
    val g: VoiceBeamGeometry
    val theme: VoiceBeamThemePreset = VoiceBeamStyle.themePreset(dark)
    val idle: Double
    val strength: Double
    val brightness: Double
    val saturation: Double
    val hueRange: Double
    val hueDuration: Double
    val baseColors: List<VoiceBeamColor> = VoiceBeamStyle.colorfulPalette(dark)

    init {
        val base = VoiceBeamStyle.resolveGeometry(options.type, dark)
        val sc = max(0.05, options.scale ?: base.scale)
        g = base.copy(
            scale = sc,
            reach = options.reach ?: base.reach,
            spread = options.spread ?: base.spread,
            flow = (options.flow ?: base.flow) * sc,
            bend = (options.bend ?: base.bend) * sc,
            bandStrength = options.bandStrength ?: base.bandStrength,
            bandWidth = (options.bandWidth ?: base.bandWidth) * sc,
            bandOffset = base.bandOffset * sc,
            bandTailOverflow = base.bandTailOverflow * sc,
            glowWidth = base.glowWidth * sc,
            glowHeight = base.glowHeight * sc,
            lobeSpacing = base.lobeSpacing * sc,
            rangeWidth = base.rangeWidth * sc,
            rangeHeight = base.rangeHeight * sc,
            coreSize = base.coreSize * sc,
            glowSize = base.glowSize * sc
        )
        idle = (options.idle ?: g.idle).coerceIn(0.0, 1.0)
        strength = (options.strength ?: g.strength ?: theme.strength).coerceIn(0.0, 1.0)
        brightness = options.brightness ?: g.brightness ?: theme.brightness
        saturation = options.saturation ?: g.saturation ?: theme.saturation
        hueRange = max(0.0, options.hueRange ?: theme.hueRange)
        hueDuration = max(0.5, options.hueDuration ?: theme.hueDuration)
    }
}

internal class VoiceBeamFrame {
    var level: Double = 0.0
    var presence: Double = 0.0
    var glow: Double = 0.4
    var h: Double = 0.8
    var w: Double = 1.0
    var lift: Double = 0.0
    var bendA: Double = 0.0
    val lobeX = DoubleArray(VoiceBeamStyle.lobes.size)
    val lobeL = DoubleArray(VoiceBeamStyle.lobes.size) { 1.0 }
    val colors = Array(VoiceBeamStyle.lobes.size) { FloatArray(3) }
    var colorMatrix = doubleArrayOf(1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)
}

/**
 * Pure-Kotlin port of `VoiceGlowEngine` / `voiceDriver.ts`.
 * Drives noise gate, soft saturation, attack/release envelope, synthetic 3-band
 * lobe modulation, sideways flow, idle breathing, bend, and W3C hue drift.
 */
internal class VoiceBeamEngine {
    private var level = 0.0
    private val bands = DoubleArray(3)
    private var phase = 0.0
    private var elapsed = 0.0
    private var lastTimeSec: Double? = null
    private var presence = 0.0

    val frame = VoiceBeamFrame()

    val isVisible: Boolean
        get() = presence > 0.002

    fun reset() {
        level = 0.0
        bands.fill(0.0)
        phase = 0.0
        elapsed = 0.0
        lastTimeSec = null
        presence = 0.0
        frame.presence = 0.0
        frame.level = 0.0
    }

    fun step(
        timeSeconds: Double,
        rawInputLevel: Double,
        active: Boolean,
        config: VoiceBeamConfig
    ): VoiceBeamFrame {
        val dt = lastTimeSec?.let { (timeSeconds - it).coerceIn(0.0, 0.05) } ?: (1.0 / 60.0)
        lastTimeSec = timeSeconds
        elapsed += dt
        val o = config.options
        val g = config.g

        // 0.6s fade in, 0.5s fade out (instant when reducedMotion is active).
        presence = if (config.reducedMotion) {
            if (active) 1.0 else 0.0
        } else {
            val fadeStep = dt / if (active) 0.6 else 0.5
            if (active) min(1.0, presence + fadeStep) else max(0.0, presence - fadeStep)
        }

        val clamped = rawInputLevel.coerceIn(0.0, 1.0)
        val rawBands0 = clamped
        val rawBands1 = clamped * (0.72 + 0.28 * sin(elapsed * 9.1))
        val rawBands2 = clamped * (0.6 + 0.4 * sin(elapsed * 13.7 + 2.0))

        val target = shape(clamped, o.threshold)
        level = follow(level, target, dt, o.attack, o.release)

        bands[0] = follow(bands[0], shape(rawBands0, o.threshold * 0.6), dt, o.attack, o.release * 1.15)
        bands[1] = follow(bands[1], shape(rawBands1, o.threshold * 0.6), dt, o.attack, o.release * 1.15)
        bands[2] = follow(bands[2], shape(rawBands2, o.threshold * 0.6), dt, o.attack, o.release * 1.15)

        val span = VoiceBeamStyle.LOBE_SPAN * g.lobeSpacing
        val breathe = if (config.reducedMotion) {
            0.5
        } else {
            0.5 + 0.5 * sin(2.0 * PI * elapsed / max(0.2, o.breatheDuration))
        }
        val eff = level + (1.0 - level) * config.idle * breathe

        frame.level = level
        frame.presence = presence * presence * (3.0 - 2.0 * presence)
        frame.glow = 0.15 + 0.85 * eff
        frame.h = 0.5 + g.reach * eff
        frame.w = 0.85 + g.spread * eff

        if (g.flow != 0.0 && !config.reducedMotion) {
            phase = (((phase + g.flow * eff * dt) % span) + span) % span
        }

        val bend = max(0.0, g.bend)
        frame.lift = bend * eff
        frame.bendA = if (bend > 0.0) min(1.0, frame.lift / bend) else 0.0

        val lobes = VoiceBeamStyle.lobes
        for (i in lobes.indices) {
            val lobe = lobes[i]
            val x = wrapX(lobe.x * g.lobeSpacing + phase, span)
            val bandLift = if (o.bands) 0.6 + 0.7 * bands[lobe.band] else 1.0
            frame.lobeX[i] = x
            frame.lobeL[i] = bandLift * edgeEnvelope(x, span)
        }

        val hue = if (config.reducedMotion || config.hueRange == 0.0) {
            0.0
        } else {
            -config.hueRange + 2.0 * config.hueRange * pingPong(elapsed / config.hueDuration)
        }
        val matrix = VoiceBeamColorMatrix.composed(
            hueDegrees = config.theme.hueBase + hue,
            brightness = config.brightness,
            saturation = config.saturation
        )
        frame.colorMatrix = matrix

        val palette = config.baseColors
        for (i in lobes.indices) {
            frame.colors[i] = VoiceBeamColorMatrix.apply(matrix, palette[i % palette.size])
        }
        return frame
    }

    companion object {
        fun shape(raw: Double, threshold: Double): Double {
            if (raw <= threshold) return 0.0
            val t = (raw - threshold) / max(0.001, 1.0 - threshold)
            return ((1.0 - exp(-3.0 * t)) / (1.0 - exp(-3.0))).coerceIn(0.0, 1.0)
        }

        fun follow(prev: Double, target: Double, dt: Double, attack: Double, release: Double): Double {
            val tau = if (target > prev) attack else release
            val a = 1.0 - exp(-dt / max(0.001, tau))
            return prev + (target - prev) * a
        }

        fun wrapX(x: Double, span: Double): Double {
            val half = span / 2.0
            val m = (x + half) % span
            return (if (m < 0.0) m + span else m) - half
        }

        fun edgeEnvelope(x: Double, span: Double): Double {
            val t = x / (span / 2.0 + 4.0)
            return max(0.0, 1.0 - t * t)
        }

        fun pingPong(phase: Double): Double = (1.0 - cos(2.0 * PI * phase)) / 2.0

        fun bell(t: Double, p: Double, sigma: Double, skew: Double): Double {
            val side = if (t < 0.0) 1.0 - skew else 1.0 + skew
            val s = max(0.05, sigma * side)
            val v = exp(-abs(t / s).pow(p))
            val tail = exp(-(1.0 / s).pow(p))
            return max(0.0, (v - tail) / (1.0 - tail))
        }

        fun tailLift(dist: Double, edge: Double, lift: Double, position: Double, curve: Double): Double {
            if (lift <= 0.0 || edge <= 0.0) return 0.0
            val start = edge * position.coerceIn(0.0, 0.98)
            if (dist <= start) return 0.0
            val u = min(1.0, (dist - start) / max(1.0, edge - start))
            return lift * u.pow(max(0.5, curve))
        }
    }
}

private const val BAND_SAMPLES = 56

private fun computeBandPointsDp(
    cw: Double,
    ch: Double,
    frame: VoiceBeamFrame,
    config: VoiceBeamConfig,
    outX: FloatArray,
    outY: FloatArray
) {
    val g = config.g
    val centre = cw / 2.0
    val half = VoiceBeamStyle.CEILING_HALF_WIDTH * g.rangeWidth * frame.w
    val apexCap = ch * 0.82 * min(1.0, g.scale)
    val apex = min(apexCap, (VoiceBeamStyle.CEILING_HEIGHT * g.rangeHeight * frame.h + frame.lift) * g.bandPosition)
    val base = ch - g.bandOffset
    val tail = g.bandTail
    val withTail = tail > 0.001
    val over = if (withTail) g.bandTailOverflow else 0.0
    val x0 = if (withTail) -over else centre - half
    val x1 = if (withTail) cw + over else centre + half
    for (i in 0..BAND_SAMPLES) {
        val x = x0 + (x1 - x0) * i.toDouble() / BAND_SAMPLES.toDouble()
        val t = ((x - centre) / max(1.0, half)).coerceIn(-1.0, 1.0)
        val edge = (if (x < centre) centre else cw - centre) + over
        val y = VoiceBeamEngine.bell(t, g.bandCurve, g.bandSpread, g.bandSkew) +
            VoiceBeamEngine.tailLift(abs(x - centre), edge, tail, g.bandTailPosition, g.bandTailCurve)
        outX[i] = x.toFloat()
        outY[i] = (base - apex * y).toFloat()
    }
}

private fun argbFromFloatRgb(rgb: FloatArray, alpha: Double): Int {
    val a = (alpha.coerceIn(0.0, 1.0) * 255.0).toInt()
    val r = (rgb[0].coerceIn(0f, 1f) * 255f).toInt()
    val g = (rgb[1].coerceIn(0f, 1f) * 255f).toInt()
    val b = (rgb[2].coerceIn(0f, 1f) * 255f).toInt()
    return (a shl 24) or (r shl 16) or (g shl 8) or b
}

private const val VOICE_GLOW_AGSL = """
uniform float2 uSize;
uniform float4 uParams0; // kind, cornerRadius, borderWidth, fadeStop
uniform float4 uParams1; // cornerFade, insetBlur, opacity, density
uniform float4 uShadow;  // r, g, b, a
uniform float4 uMaskGeom;  // cx, cy, rx, ry
uniform float4 uMaskShape; // mid, tail, enabled, 0
uniform float4 uHiGeom;    // cx, cy, rx, ry
uniform float4 uHiColor;   // r, g, b, a0
uniform float4 uHiStops;   // p1, a1, p2, enabled
uniform float4 uL0g; uniform float4 uL0c;
uniform float4 uL1g; uniform float4 uL1c;
uniform float4 uL2g; uniform float4 uL2c;
uniform float4 uL3g; uniform float4 uL3c;
uniform float4 uL4g; uniform float4 uL4c;
uniform float4 uL5g; uniform float4 uL5c;
uniform float4 uL6g; uniform float4 uL6c;

float roundedRectSDF(float2 p, float2 halfSize, float radius) {
    float2 q = abs(p) - halfSize + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

float4 srcOver(float4 src, float4 dst) {
    return src + dst * (1.0 - src.a);
}

float maskAlpha(float d, float mid, float tail) {
    if (d >= 1.0) return 0.0;
    if (d <= mid) return mix(1.0, 0.5, d / max(mid, 0.0001));
    if (tail < 0.0) return mix(0.5, 0.0, (d - mid) / max(1.0 - mid, 0.0001));
    if (d <= 0.85) return mix(0.5, tail, (d - mid) / max(0.85 - mid, 0.0001));
    return mix(tail, 0.0, (d - 0.85) / 0.15);
}

float ellipseDistance(float2 p, float2 c, float2 r) {
    if (r.x <= 0.0 || r.y <= 0.0) return 1000000.0;
    return length((p - c) / r);
}

float4 applyLobe(float4 col, float2 pos, float4 geom, float4 lc, float fadeStop) {
    float d = ellipseDistance(pos, geom.xy, geom.zw);
    float a = lc.a * max(0.0, 1.0 - d / fadeStop);
    if (a <= 0.0) return col;
    return srcOver(float4(lc.rgb, 1.0) * a, col);
}

half4 main(float2 fragCoord) {
    float density = max(uParams1.w, 0.5);
    float2 position = fragCoord / density;
    float kind = uParams0.x;
    float radius = uParams0.y;
    float borderWidth = uParams0.z;
    float fadeStop = max(uParams0.w, 0.01);
    float cornerFade = max(uParams1.x, 0.01);
    float insetBlur = uParams1.y;
    float opacity = uParams1.z;
    float aa = 0.5 / density;

    float2 center = uSize * 0.5;
    float2 rel = position - center;

    float m = 1.0;
    if (uMaskShape.z > 0.5) {
        float d = ellipseDistance(position, uMaskGeom.xy, uMaskGeom.zw);
        m = maskAlpha(d, uMaskShape.x, uMaskShape.y);
    }
    if (kind > 2.5) {
        return half4(m, m, m, m);
    }

    float outerSDF = roundedRectSDF(rel, center, radius);
    float outerCov = 1.0 - smoothstep(-aa, aa, outerSDF);
    float geom = 1.0;
    if (kind < 0.5) {
        float innerR = max(radius - borderWidth, 0.0);
        float innerSDF = roundedRectSDF(rel, center - borderWidth, innerR);
        float innerCov = 1.0 - smoothstep(-aa, aa, innerSDF);
        geom = max(outerCov - innerCov, 0.0);
    } else if (kind < 1.5) {
        float y = position.y;
        float x = position.x;
        float v = max(max(0.0, 1.0 - y / cornerFade), max(0.0, 1.0 - (uSize.y - y) / cornerFade));
        float h = max(max(0.0, 1.0 - x / cornerFade), max(0.0, 1.0 - (uSize.x - x) / cornerFade));
        geom = outerCov * (v + h * (1.0 - v));
    }
    if (geom * m <= 0.0) return half4(0.0);

    // Lobes composited back-to-front so lobe 0 sits on top (CSS order).
    float4 col = float4(0.0);
    col = applyLobe(col, position, uL6g, uL6c, fadeStop);
    col = applyLobe(col, position, uL5g, uL5c, fadeStop);
    col = applyLobe(col, position, uL4g, uL4c, fadeStop);
    col = applyLobe(col, position, uL3g, uL3c, fadeStop);
    col = applyLobe(col, position, uL2g, uL2c, fadeStop);
    col = applyLobe(col, position, uL1g, uL1c, fadeStop);
    col = applyLobe(col, position, uL0g, uL0c, fadeStop);

    if (uHiStops.w > 0.5) {
        float d = ellipseDistance(position, uHiGeom.xy, uHiGeom.zw);
        float a0 = uHiColor.a;
        float p1 = uHiStops.x;
        float a1 = uHiStops.y;
        float p2 = uHiStops.z;
        float a = d <= p1 ? mix(a0, a1, d / max(p1, 0.0001))
                : (d < p2 ? mix(a1, 0.0, (d - p1) / max(p2 - p1, 0.0001)) : 0.0);
        if (a > 0.0) {
            col = srcOver(float4(uHiColor.rgb, 1.0) * a, col);
        }
    }

    if (kind > 0.5 && kind < 1.5 && uShadow.a > 0.0) {
        float e = -outerSDF;
        float s = uShadow.a * (1.0 - smoothstep(1.0 - insetBlur, 1.0 + insetBlur, e));
        col = srcOver(float4(uShadow.rgb, 1.0) * s, col);
    }

    float k = geom * m * opacity;
    return half4(col * k);
}
"""

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private fun configureLayerShader(
    shader: RuntimeShader,
    widthDp: Float,
    heightDp: Float,
    density: Float,
    kind: Int,
    frame: VoiceBeamFrame,
    config: VoiceBeamConfig,
    lobeAlpha: Double,
    sw: Double,
    sh: Double,
    lobeY: Double,
    includeHighlight: Boolean,
    maskW: Double?,
    maskH: Double?,
    maskMid: Double,
    maskTail: Double,
    fadeStop: Double,
    opacity: Double
) {
    val g = config.g
    val theme = config.theme
    val shadowRgb = VoiceBeamColorMatrix.apply(frame.colorMatrix, theme.innerShadowColor)

    shader.setFloatUniform("uSize", widthDp, heightDp)
    shader.setFloatUniform(
        "uParams0",
        kind.toFloat(),
        config.cornerRadiusDp.toFloat(),
        VoiceBeamStyle.BORDER_WIDTH.toFloat(),
        fadeStop.toFloat()
    )
    shader.setFloatUniform(
        "uParams1",
        (28.0 * g.scale).toFloat(),
        (9.0 * g.scale).toFloat(),
        opacity.toFloat(),
        density
    )
    shader.setFloatUniform(
        "uShadow",
        shadowRgb[0],
        shadowRgb[1],
        shadowRgb[2],
        theme.innerShadowAlpha.toFloat()
    )

    if (maskW != null && maskH != null) {
        val rx = (maskW * g.rangeWidth * frame.w).toFloat()
        val ry = (maskH * g.rangeHeight * frame.h + frame.lift).toFloat()
        shader.setFloatUniform("uMaskGeom", widthDp / 2f, heightDp, rx, ry)
        shader.setFloatUniform("uMaskShape", maskMid.toFloat(), maskTail.toFloat(), 1f, 0f)
    } else {
        shader.setFloatUniform("uMaskGeom", 0f, 0f, 1f, 1f)
        shader.setFloatUniform("uMaskShape", 0.5f, -1f, 0f, 0f)
    }

    if (includeHighlight) {
        val dark = config.dark
        val rx = ((if (dark) 30.0 else 40.0) * g.coreSize * frame.w).toFloat()
        val ry = (30.0 * g.coreSize * frame.h).toFloat()
        val hiBase = if (dark) VoiceBeamColor(255.0, 255.0, 255.0) else VoiceBeamColor(0.0, 0.0, 0.0)
        val hiRgb = VoiceBeamColorMatrix.apply(frame.colorMatrix, hiBase)
        shader.setFloatUniform("uHiGeom", widthDp / 2f, heightDp + 2f, rx, ry)
        shader.setFloatUniform("uHiColor", hiRgb[0], hiRgb[1], hiRgb[2], if (dark) 0.45f else 0.55f)
        if (dark) {
            shader.setFloatUniform("uHiStops", 0.30f, 0.14f, 0.65f, 1f)
        } else {
            shader.setFloatUniform("uHiStops", 0.35f, 0.22f, 0.70f, 1f)
        }
    } else {
        shader.setFloatUniform("uHiGeom", 0f, 0f, 1f, 1f)
        shader.setFloatUniform("uHiColor", 0f, 0f, 0f, 0f)
        shader.setFloatUniform("uHiStops", 0.3f, 0f, 0.65f, 0f)
    }

    val lobes = VoiceBeamStyle.lobes
    val geomNames = arrayOf("uL0g", "uL1g", "uL2g", "uL3g", "uL4g", "uL5g", "uL6g")
    val colorNames = arrayOf("uL0c", "uL1c", "uL2c", "uL3c", "uL4c", "uL5c", "uL6c")
    for (i in lobes.indices) {
        val lobe = lobes[i]
        val rx = (round(lobe.w * sw) * frame.w).toFloat()
        val ry = (round(lobe.h * sh) * frame.h * frame.lobeL[i]).toFloat()
        val cx = (widthDp / 2.0 + frame.lobeX[i] * frame.w).toFloat()
        val cy = (heightDp + lobeY).toFloat()
        val col = frame.colors[i]
        shader.setFloatUniform(geomNames[i], cx, cy, rx, ry)
        shader.setFloatUniform(colorNames[i], col[0], col[1], col[2], lobeAlpha.toFloat())
    }
}

private class BandScratch {
    val ptsX = FloatArray(BAND_SAMPLES + 1)
    val ptsY = FloatArray(BAND_SAMPLES + 1)
    val path = Path()
    val belowPath = Path()
    val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    val washPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
    }
    val fallbackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
    }
    val matrix = Matrix()
}

private fun drawBandAndCoreWash(
    canvas: android.graphics.Canvas,
    widthPx: Float,
    heightPx: Float,
    density: Float,
    frame: VoiceBeamFrame,
    config: VoiceBeamConfig,
    scratch: BandScratch
) {
    val cw = widthPx / density.toDouble()
    val ch = heightPx / density.toDouble()
    if (cw <= 0.0 || ch <= 0.0) return

    computeBandPointsDp(cw, ch, frame, config, scratch.ptsX, scratch.ptsY)
    val g = config.g
    val alpha = min(1.0, 0.6 * g.bandStrength * frame.bendA)
    val layerOpacity = frame.presence * config.strength

    if (alpha >= 0.005 && g.bandWidth > 0.0 && layerOpacity > 0.002) {
        val bandColors = VoiceBeamStyle.bandColors(config.dark)
        val coreRgb = VoiceBeamColorMatrix.apply(frame.colorMatrix, bandColors.core)
        val aboveRgb = VoiceBeamColorMatrix.apply(frame.colorMatrix, bandColors.above)
        val midRgb = VoiceBeamColorMatrix.apply(frame.colorMatrix, bandColors.mid)
        val belowRgb = VoiceBeamColorMatrix.apply(frame.colorMatrix, bandColors.below)

        val bw = g.bandWidth * (1.0 + 0.35 * frame.level)
        val split = g.bandAberration * (0.35 + 0.65 * frame.level)
        val dy = (4.0 + 12.0 * split) * g.scale
        val dx = 4.0 * split * g.scale
        val base = (if (config.dark) 0.42 else 0.4) * alpha * layerOpacity
        val thicknessPx = (14.0 * bw * density).toFloat()
        val blurPx = ((3.5 * g.bandWidth / 2.0) * density).toFloat().coerceAtLeast(0.5f)
        val fadeStop = if (g.bandTail > 0.0) 0.015f else 0.18f
        val x0Px = scratch.ptsX[0] * density
        val x1Px = scratch.ptsX[BAND_SAMPLES] * density

        fun makeGradient(rgb: FloatArray, a: Double): LinearGradient {
            val clear = argbFromFloatRgb(rgb, 0.0)
            val solid = argbFromFloatRgb(rgb, a)
            return LinearGradient(
                x0Px, 0f, x1Px, 0f,
                intArrayOf(clear, solid, solid, clear),
                floatArrayOf(0f, fadeStop, 1f - fadeStop, 1f),
                Shader.TileMode.CLAMP
            )
        }

        fun buildPath(oxDp: Double, oyDp: Double) {
            val ox = (oxDp * density).toFloat()
            val oy = (oyDp * density).toFloat()
            scratch.path.rewind()
            scratch.path.moveTo(scratch.ptsX[0] * density + ox, scratch.ptsY[0] * density + oy)
            for (i in 1..BAND_SAMPLES) {
                scratch.path.lineTo(scratch.ptsX[i] * density + ox, scratch.ptsY[i] * density + oy)
            }
        }

        val paint = scratch.strokePaint
        // Halo
        paint.maskFilter = BlurMaskFilter((blurPx * 3f).coerceAtLeast(0.5f), BlurMaskFilter.Blur.NORMAL)
        paint.shader = makeGradient(coreRgb, base * 0.3)
        paint.strokeWidth = thicknessPx * 2.2f
        buildPath(0.0, 0.0)
        canvas.drawPath(scratch.path, paint)

        // Ridge fringes
        paint.maskFilter = BlurMaskFilter(blurPx, BlurMaskFilter.Blur.NORMAL)
        val rampW = floatArrayOf(1f, 0.72f, 0.46f, 0.22f)
        val rampA = doubleArrayOf(0.16, 0.20, 0.26, 0.34)
        val ridgeRgbs = arrayOf(aboveRgb, midRgb, belowRgb, coreRgb)
        val ridgeAlphas = doubleArrayOf(1.0, 0.55, 1.0, 0.9)
        val ridgeOx = doubleArrayOf(dx, dx * 0.35, -dx, 0.0)
        val ridgeOy = doubleArrayOf(-dy, -dy * 0.35, dy, 0.0)

        for (r in ridgeRgbs.indices) {
            buildPath(ridgeOx[r], ridgeOy[r])
            for (k in rampW.indices) {
                paint.shader = makeGradient(ridgeRgbs[r], base * ridgeAlphas[r] * rampA[k])
                paint.strokeWidth = max(0.6f * density, thicknessPx * rampW[k])
                canvas.drawPath(scratch.path, paint)
            }
        }
        paint.shader = null
        paint.maskFilter = null
    }

    // Light-theme white epicentre wash below the band line
    val coreLight = g.coreLight.coerceIn(0.0, 3.0)
    if (coreLight > 0.0) {
        val boost = (coreLight - 1.0).coerceIn(0.0, 2.0)
        val b1 = min(1.0, boost)
        val b2 = max(0.0, boost - 1.0)
        val grow = 1.0 + 0.3 * boost
        val solid = ((45.0 * b1 + 27.0 * b2) / 100.0).toFloat()
        val midStop = ((40.0 + 25.0 * b1 + 15.0 * b2) / 100.0).toFloat()
        val midAlpha = min(1.0, 0.55 + 0.35 * b1 + 0.1 * b2)
        val endStop = ((72.0 + 14.0 * b1 + 8.0 * b2) / 100.0).toFloat()
        // Matches iOS VoiceGlowLayers.swift, where VoiceGlowBand applies
        // `.opacity(f.presence * c.strength)` across both the band and core wash.
        val washOpacity = frame.presence * min(1.0, frame.glow * min(1.0, coreLight) * (1.6 + 1.4 * boost)) * config.strength
        val rxPx = (120.0 * g.coreLightWidth * grow * g.scale * frame.w * density).toFloat()
        val ryPx = ((70.0 * g.coreLightHeight * grow * g.scale * frame.h + frame.lift) * density).toFloat()
        if (washOpacity > 0.005 && rxPx > 1f && ryPx > 1f) {
            scratch.belowPath.rewind()
            scratch.belowPath.moveTo(scratch.ptsX[0] * density, heightPx + 40f * density)
            for (i in 0..BAND_SAMPLES) {
                scratch.belowPath.lineTo(scratch.ptsX[i] * density, scratch.ptsY[i] * density)
            }
            scratch.belowPath.lineTo(scratch.ptsX[BAND_SAMPLES] * density, heightPx + 40f * density)
            scratch.belowPath.close()

            val white = floatArrayOf(1f, 1f, 1f)
            val grad = RadialGradient(
                0f, 0f, rxPx,
                intArrayOf(
                    argbFromFloatRgb(white, washOpacity),
                    argbFromFloatRgb(white, washOpacity),
                    argbFromFloatRgb(white, washOpacity * midAlpha),
                    0
                ),
                floatArrayOf(0f, solid, midStop, endStop),
                Shader.TileMode.CLAMP
            )
            scratch.matrix.reset()
            scratch.matrix.setScale(1f, ryPx / rxPx)
            scratch.matrix.postTranslate(widthPx / 2f, heightPx)
            grad.setLocalMatrix(scratch.matrix)

            val washPaint = scratch.washPaint
            washPaint.shader = grad
            washPaint.maskFilter = BlurMaskFilter(
                (max(0.5, 8.0 * g.glowSize) * density).toFloat(),
                BlurMaskFilter.Blur.NORMAL
            )
            canvas.save()
            canvas.clipPath(scratch.belowPath)
            canvas.drawRect(0f, 0f, widthPx, heightPx, washPaint)
            canvas.restore()
            washPaint.shader = null
            washPaint.maskFilter = null
        }
    }
}

private fun drawLegacyGlowLayers(
    canvas: android.graphics.Canvas,
    widthPx: Float,
    heightPx: Float,
    density: Float,
    frame: VoiceBeamFrame,
    config: VoiceBeamConfig,
    scratch: BandScratch
) {
    val g = config.g
    val theme = config.theme
    val base = frame.presence * frame.glow * config.strength
    if (base <= 0.002) return
    val fade = (round(70.0 * g.softness).coerceIn(40.0, 95.0) / 100.0).toFloat()
    val lobes = VoiceBeamStyle.lobes
    val paint = scratch.fallbackPaint

    fun drawLobes(sw: Double, sh: Double, yDp: Double, alpha: Double, blurDp: Double) {
        val totalAlpha = alpha.coerceIn(0.0, 1.0)
        if (totalAlpha <= 0.002) return
        paint.maskFilter = if (blurDp > 0.0) {
            BlurMaskFilter((blurDp * density).toFloat().coerceAtLeast(0.5f), BlurMaskFilter.Blur.NORMAL)
        } else {
            null
        }
        for (i in lobes.indices.reversed()) {
            val lobe = lobes[i]
            val rx = (round(lobe.w * sw) * frame.w * density).toFloat()
            val ry = (round(lobe.h * sh) * frame.h * frame.lobeL[i] * density).toFloat()
            if (rx <= 1f || ry <= 1f) continue
            val cx = ((widthPx / (2.0 * density) + frame.lobeX[i] * frame.w) * density).toFloat()
            val cy = heightPx + (yDp * density).toFloat()
            val col = frame.colors[i]
            val grad = RadialGradient(
                0f, 0f, rx,
                intArrayOf(argbFromFloatRgb(col, totalAlpha), 0),
                floatArrayOf(0f, fade),
                Shader.TileMode.CLAMP
            )
            scratch.matrix.reset()
            scratch.matrix.setScale(1f, ry / rx)
            scratch.matrix.postTranslate(cx, cy)
            grad.setLocalMatrix(scratch.matrix)
            paint.shader = grad
            canvas.drawRect(0f, 0f, widthPx, heightPx, paint)
        }
        paint.shader = null
        paint.maskFilter = null
    }

    drawLobes(
        sw = g.glowWidth * 0.9 * g.innerScale,
        sh = g.glowHeight * 0.9 * g.innerScale * g.innerHeight,
        yDp = 0.0,
        alpha = 0.46 * min(1.0, base * theme.innerOpacity * g.innerOpacity),
        blurDp = 0.0
    )
    drawLobes(
        sw = g.glowWidth * 1.15 * g.bloomScale,
        sh = g.glowHeight * 1.5 * g.bloomScale * g.bloomHeight,
        yDp = 0.0,
        alpha = (if (config.dark) 0.9 else 0.7) * min(1.0, base * theme.bloomOpacity * g.bloomOpacity),
        blurDp = max(0.5, 10.0 * g.glowSize)
    )
}

/**
 * Sound-reactive glow overlay ported from Libraries.dev `voice-glow` / `VoiceGlowKit`.
 * Renders inner light, 1dp edge stroke, blurred bloom, and chromatic band along the
 * bottom edge of the clipped host without intercepting touch input or accessibility focus.
 */
@Composable
internal fun VoiceBeamOverlay(
    active: Boolean,
    levelProvider: () -> Double,
    dark: Boolean,
    cornerRadius: Dp,
    options: VoiceBeamOptions = RecordingVoiceBeamOptions,
    reducedMotion: Boolean = false,
    modifier: Modifier = Modifier
) {
    val engine = remember { VoiceBeamEngine() }
    val scratch = remember { BandScratch() }
    // Plain state holder (no `by` delegate in composition) so per-frame ticks
    // invalidate only draw/graphicsLayer phases and never recompose the pill.
    val frameTick = remember { mutableIntStateOf(0) }
    var visible by remember { mutableStateOf(active) }

    val config = remember(options, dark, cornerRadius, reducedMotion) {
        VoiceBeamConfig(
            options = options,
            dark = dark,
            cornerRadiusDp = cornerRadius.value.toDouble(),
            reducedMotion = reducedMotion
        )
    }

    LaunchedEffect(active, config) {
        if (!active && !engine.isVisible) {
            engine.reset()
            visible = false
            frameTick.intValue++
            return@LaunchedEffect
        }
        visible = true
        // Drive ticks with delay rather than withFrameNanos so Compose's
        // MonotonicFrameClock and Espresso idling stay responsive while recording.
        val stepDelayMs = if (config.reducedMotion) 33L else 24L
        while (active || engine.isVisible) {
            engine.step(
                timeSeconds = System.nanoTime() / 1_000_000_000.0,
                rawInputLevel = levelProvider(),
                active = active,
                config = config
            )
            frameTick.intValue++
            if (!active && !engine.isVisible) break
            delay(stepDelayMs)
        }
        if (!active && !engine.isVisible) {
            visible = false
        }
    }

    if (!visible) return

    val shape = RoundedCornerShape(cornerRadius)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        VoiceBeamShaderLayers(
            engine = engine,
            config = config,
            scratch = scratch,
            readTick = { frameTick.intValue },
            shape = shape,
            modifier = modifier
        )
    } else {
        Canvas(
            modifier = modifier
                .clip(shape)
                .clearAndSetSemantics { }
        ) {
            readFrameTick(frameTick.intValue)
            val f = engine.frame
            if (f.presence <= 0.002) return@Canvas
            drawIntoCanvas { canvas ->
                val native = canvas.nativeCanvas
                drawLegacyGlowLayers(native, size.width, size.height, density, f, config, scratch)
                drawBandAndCoreWash(native, size.width, size.height, density, f, config, scratch)
            }
        }
    }
    // Keep the spectrum at the lower edge so the timer retains a dark backdrop.
    val rim = remember {
        listOf(
            0f to Color(0x00c878ff), .18f to Color(0xffd58cff), .34f to Color(0xffff7ab8),
            .48f to Color(0xffffb36b), .56f to Color(0xffffe48a), .68f to Color(0xff8ff0b8),
            .82f to Color(0xff6fd3ff), 1f to Color(0x006fd3ff)
        ).zipWithNext { (start, from), (end, to) ->
            Triple(start, end, Brush.horizontalGradient(listOf(from, to)))
        }
    }
    Box(modifier.clip(shape).drawWithCache {
        val bloom = Brush.radialGradient(
            0f to Color(0x9ea032b4), .48f to Color(0x476e238c), .78f to Color.Transparent,
            center = Offset(size.width * .42f, size.height * 1.3f), radius = size.height
        )
        onDrawBehind {
            readFrameTick(frameTick.intValue)
            val level = engine.frame.level.toFloat().coerceIn(.12f, 1f)
            val presence = engine.frame.presence.toFloat().coerceIn(0f, 1f)
            drawRect(bloom, alpha = presence * (.12f + .88f * level), blendMode = BlendMode.Screen)
            val span = size.width * .72f
            val height = 3.dp.toPx()
            for ((start, end, brush) in rim) {
                inset(size.width * .14f + start * span, size.height - height,
                    size.width * .14f + (1 - end) * span, 0f) {
                    drawRect(brush, alpha = presence * (.12f + .7f * level), blendMode = BlendMode.Screen)
                }
            }
        }
    })
}

private fun readFrameTick(@Suppress("UNUSED_PARAMETER") tick: Int) = Unit

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
@Composable
private fun VoiceBeamShaderLayers(
    engine: VoiceBeamEngine,
    config: VoiceBeamConfig,
    scratch: BandScratch,
    readTick: () -> Int,
    shape: RoundedCornerShape,
    modifier: Modifier
) {
    val innerShader = remember { RuntimeShader(VOICE_GLOW_AGSL) }
    val strokeShader = remember { RuntimeShader(VOICE_GLOW_AGSL) }
    val bloomShader = remember { RuntimeShader(VOICE_GLOW_AGSL) }
    val maskShader = remember { RuntimeShader(VOICE_GLOW_AGSL) }
    val innerBrush = remember(innerShader) { ShaderBrush(innerShader) }
    val strokeBrush = remember(strokeShader) { ShaderBrush(strokeShader) }
    val bloomBrush = remember(bloomShader) { ShaderBrush(bloomShader) }
    val maskBrush = remember(maskShader) { ShaderBrush(maskShader) }

    Box(
        modifier = modifier
            .clip(shape)
            .clearAndSetSemantics { }
    ) {
        // Layers 1 & 2: inner light (z1) + 1dp edge stroke with hot core (z2).
        Canvas(modifier = Modifier.fillMaxSize()) {
            readFrameTick(readTick())
            val f = engine.frame
            if (f.presence <= 0.002 || size.width <= 0f || size.height <= 0f) return@Canvas
            val g = config.g
            val theme = config.theme
            val base = f.presence * f.glow * config.strength
            val fade = round(70.0 * g.softness).coerceIn(40.0, 95.0) / 100.0
            val wDp = size.width / density
            val hDp = size.height / density

            configureLayerShader(
                shader = innerShader,
                widthDp = wDp,
                heightDp = hDp,
                density = density,
                kind = 1,
                frame = f,
                config = config,
                lobeAlpha = 0.46,
                sw = g.glowWidth * 0.9 * g.innerScale,
                sh = g.glowHeight * 0.9 * g.innerScale * g.innerHeight,
                lobeY = 0.0,
                includeHighlight = false,
                maskW = 170.0,
                maskH = 64.0,
                maskMid = 0.45,
                maskTail = 0.3,
                fadeStop = fade,
                opacity = min(1.0, base * theme.innerOpacity * g.innerOpacity)
            )
            drawRect(brush = innerBrush)

            configureLayerShader(
                shader = strokeShader,
                widthDp = wDp,
                heightDp = hDp,
                density = density,
                kind = 0,
                frame = f,
                config = config,
                lobeAlpha = 1.0,
                sw = g.glowWidth * g.strokeScale,
                sh = g.glowHeight * g.strokeScale,
                lobeY = 2.0,
                includeHighlight = true,
                maskW = 170.0,
                maskH = 64.0,
                maskMid = 0.45,
                maskTail = -1.0,
                fadeStop = fade,
                opacity = min(1.0, base * theme.strokeOpacity * g.strokeOpacity)
            )
            drawRect(brush = strokeBrush)
        }

        // Layer 3: blurred bloom masked to the taller ceiling ellipse (z3).
        Box(
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    readFrameTick(readTick())
                    val f = engine.frame
                    val base = f.presence * f.glow * config.strength
                    compositingStrategy = CompositingStrategy.Offscreen
                    alpha = min(1.0, base * config.theme.bloomOpacity * config.g.bloomOpacity).toFloat()
                }
        ) {
            Canvas(
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        val blurPx = (max(0.5, 10.0 * config.g.glowSize) * density).toFloat()
                        renderEffect = RenderEffect.createBlurEffect(
                            blurPx,
                            blurPx,
                            Shader.TileMode.CLAMP
                        ).asComposeRenderEffect()
                    }
            ) {
                readFrameTick(readTick())
                val f = engine.frame
                if (f.presence <= 0.002 || size.width <= 0f || size.height <= 0f) return@Canvas
                val g = config.g
                val fade = round(70.0 * g.softness).coerceIn(40.0, 95.0) / 100.0
                val bloomFade = min(95.0, fade * 100.0 + 2.0) / 100.0
                val wDp = size.width / density
                val hDp = size.height / density

                configureLayerShader(
                    shader = bloomShader,
                    widthDp = wDp,
                    heightDp = hDp,
                    density = density,
                    kind = 2,
                    frame = f,
                    config = config,
                    lobeAlpha = if (config.dark) 0.9 else 0.7,
                    sw = g.glowWidth * 1.15 * g.bloomScale,
                    sh = g.glowHeight * 1.5 * g.bloomScale * g.bloomHeight,
                    lobeY = 0.0,
                    includeHighlight = false,
                    maskW = null,
                    maskH = null,
                    maskMid = 0.35,
                    maskTail = -1.0,
                    fadeStop = bloomFade,
                    opacity = 1.0
                )
                drawRect(brush = bloomBrush)
            }

            Canvas(modifier = Modifier.fillMaxSize()) {
                readFrameTick(readTick())
                val f = engine.frame
                if (f.presence <= 0.002 || size.width <= 0f || size.height <= 0f) return@Canvas
                val wDp = size.width / density
                val hDp = size.height / density
                configureLayerShader(
                    shader = maskShader,
                    widthDp = wDp,
                    heightDp = hDp,
                    density = density,
                    kind = 3,
                    frame = f,
                    config = config,
                    lobeAlpha = 0.0,
                    sw = 1.0,
                    sh = 1.0,
                    lobeY = 0.0,
                    includeHighlight = false,
                    maskW = 200.0,
                    maskH = 130.0,
                    maskMid = 0.35,
                    maskTail = -1.0,
                    fadeStop = 1.0,
                    opacity = 1.0
                )
                drawRect(brush = maskBrush, blendMode = BlendMode.DstIn)
            }
        }

        // Layer 4: organic bell band with chromatic fringes + light-theme epicentre wash (z4).
        Canvas(modifier = Modifier.fillMaxSize()) {
            readFrameTick(readTick())
            val f = engine.frame
            if (f.presence <= 0.002 || size.width <= 0f || size.height <= 0f) return@Canvas
            drawIntoCanvas { canvas ->
                drawBandAndCoreWash(canvas.nativeCanvas, size.width, size.height, density, f, config, scratch)
            }
        }
    }
}
