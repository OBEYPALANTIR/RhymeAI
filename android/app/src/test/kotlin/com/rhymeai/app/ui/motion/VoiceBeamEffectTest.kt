package com.rhymeai.app.ui.motion

import androidx.compose.ui.unit.dp
import com.rhymeai.app.service.VoiceMemoService
import com.rhymeai.app.ui.theme.DesignTokens
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VoiceBeamEffectTest {

    @Test
    fun recordingOptionsUseTheLibraryPillPresetWithAQuickAttackAndARoomNoiseGate() {
        assertEquals(VoiceBeamType.PILL, RecordingVoiceBeamOptions.type)
        assertEquals(0.095, RecordingVoiceBeamOptions.attack, 1e-9)
        // Libraries.dev documents threshold 0-0.3; 0.3 is -42 dB on the -60..0 dB mic level.
        assertEquals(0.3, RecordingVoiceBeamOptions.threshold, 1e-9)
        assertEquals(0.3, RecordingVoiceBeamOptions.idle!!, 1e-9)
        // The saturated dark-theme palette on every appearance (matches iOS RecordingVoiceGlow.theme).
        assertEquals(true, RecordingVoiceBeamDarkGlow)
        // Geometry and strength come from the pill and theme presets, not overrides.
        assertNull(RecordingVoiceBeamOptions.scale)
        assertNull(RecordingVoiceBeamOptions.strength)
    }

    @Test
    fun voiceBeamCornerRadiusMatchesTheUnBlockPillHost() {
        // The glow clips to the 56dp-tall UnBlock pill's fully rounded ends.
        assertEquals(56.dp, DesignTokens.EditorChrome.fabSize)
        assertEquals(DesignTokens.EditorChrome.fabSize, DesignTokens.Radius.pill * 2)
    }

    @Test
    fun configResolvesThePillPresetAndScalesItsGeometry() {
        val darkConfig = micConfig(dark = true, reducedMotion = false)
        assertEquals(1.0, darkConfig.strength, 1e-9)
        assertEquals(0.45, darkConfig.g.scale, 1e-9)
        assertEquals(0.0, darkConfig.g.flow, 1e-9)
        assertEquals(23.0 * 0.45, darkConfig.g.bend, 1e-9)
        assertEquals(1.85 * 0.45, darkConfig.g.bandWidth, 1e-9)
        assertEquals(0.45 * 0.45, darkConfig.g.lobeSpacing, 1e-9)
        assertEquals(0.7 * 0.45, darkConfig.g.rangeHeight, 1e-9)
        assertEquals(1.35, darkConfig.brightness, 1e-9)
        assertEquals(1.5, darkConfig.saturation, 1e-9)
        assertEquals(0.0, darkConfig.g.coreLight, 1e-9)

        val lightConfig = micConfig(dark = false, reducedMotion = false)
        assertEquals(0.8, lightConfig.strength, 1e-9)
        assertEquals(1.8, lightConfig.g.coreLight, 1e-9)
        assertEquals(2.0, lightConfig.g.bandStrength, 1e-9)
    }

    @Test
    fun allSevenRainbowLobesSitInsideTheUnBlockPill() {
        // Half the pill's straight run: the lobe centres stay clear of its rounded ends.
        val radius = (DesignTokens.EditorChrome.unBlockExtendedWidth - DesignTokens.EditorChrome.fabSize).value / 2.0
        for (dark in listOf(true, false)) {
            val engine = VoiceBeamEngine()
            val frame = engine.step(0.0, rawInputLevel = 0.0, active = true, config = micConfig(dark, reducedMotion = true))
            frame.lobeX.forEachIndexed { i, x ->
                assertTrue("lobe $i at ${x}dp falls outside the pill's ${radius}dp half-run", abs(x) < radius)
            }
            val distinct = frame.colors.map { rgb -> rgb.joinToString { c -> "%.2f".format(c) } }.toSet()
            assertEquals("each lobe keeps its own palette colour", VoiceBeamStyle.lobes.size, distinct.size)
        }
    }

    @Test
    fun speechSwellsTheUnBlockGlowWhileRoomNoiseStaysCalmAtTheBottom() {
        // Real path: MediaRecorder peak -> VoiceMemoService.normalizeAmplitude -> engine.
        val roomNoise = VoiceMemoService.normalizeAmplitude(150).toDouble() // about -47 dBFS
        val speech = VoiceMemoService.normalizeAmplitude(6000).toDouble() // about -15 dBFS
        val pillHeight = DesignTokens.EditorChrome.fabSize.value.toDouble()

        for (dark in listOf(true, false)) {
            val config = micConfig(dark, reducedMotion = true)
            val silent = settle(config, roomNoise)
            val loud = settle(config, speech)
            // How far the glow's range ellipse climbs from the circle's bottom edge.
            val silentTop = 64.0 * config.g.rangeHeight * silent.h + silent.lift
            val loudTop = 64.0 * config.g.rangeHeight * loud.h + loud.lift

            assertEquals("room noise is gated to silence", 0.0, silent.level, 1e-9)
            assertTrue("speech level ${loud.level} should be near full", loud.level > 0.8)
            assertTrue("silent glow $silentTop dp should stay in the bottom third", silentTop < pillHeight / 3.0)
            assertTrue("speaking glow $loudTop dp should climb past the middle", loudTop > pillHeight / 2.0)
            assertTrue("speech should raise the glow ${loudTop / silentTop}x", loudTop > silentTop * 2.5)
            assertTrue("speech should at least treble the glow opacity", loud.glow > silent.glow * 3.0)
        }
    }

    @Test
    fun shapeAppliesNoiseGateAndSoftSaturation() {
        assertEquals(0.0, VoiceBeamEngine.shape(0.0, 0.015), 1e-9)
        assertEquals(0.0, VoiceBeamEngine.shape(0.015, 0.015), 1e-9)
        assertEquals(1.0, VoiceBeamEngine.shape(1.0, 0.015), 1e-9)
        val mid = VoiceBeamEngine.shape(0.5, 0.015)
        assertTrue("Soft saturation should lift mid-level speech above linear", mid > 0.5 && mid < 1.0)
    }

    @Test
    fun envelopeRisesFasterOnAttackThanItFallsOnRelease() {
        val config = VoiceBeamConfig(
            options = RecordingVoiceBeamOptions,
            dark = true,
            cornerRadiusDp = 28.0,
            reducedMotion = false
        )
        val engine = VoiceBeamEngine()
        // Step 10 frames (~167ms) at loud level.
        var t = 0.0
        repeat(10) {
            t += 1.0 / 60.0
            engine.step(timeSeconds = t, rawInputLevel = 1.0, active = true, config = config)
        }
        val peakAfterAttack = engine.frame.level
        assertTrue("0.095s attack should rise past 0.75 within 167ms, got $peakAfterAttack", peakAfterAttack > 0.75)

        // Step 10 frames (~167ms) at silence: 0.86s release decays much more slowly.
        repeat(10) {
            t += 1.0 / 60.0
            engine.step(timeSeconds = t, rawInputLevel = 0.0, active = true, config = config)
        }
        val afterRelease = engine.frame.level
        val riseDelta = peakAfterAttack
        val fallDelta = peakAfterAttack - afterRelease
        assertTrue("Attack delta ($riseDelta) must exceed release delta ($fallDelta)", riseDelta > fallDelta * 2.0)
    }

    @Test
    fun engineFadesInWhileActiveAndSettlesInvisibleAfterStop() {
        val config = VoiceBeamConfig(
            options = RecordingVoiceBeamOptions,
            dark = true,
            cornerRadiusDp = 28.0,
            reducedMotion = false
        )
        val engine = VoiceBeamEngine()
        var t = 0.0
        repeat(45) {
            t += 1.0 / 60.0
            engine.step(timeSeconds = t, rawInputLevel = 0.55, active = true, config = config)
        }
        assertTrue(engine.isVisible)
        assertEquals(1.0, engine.frame.presence, 1e-6)

        repeat(40) {
            t += 1.0 / 60.0
            engine.step(timeSeconds = t, rawInputLevel = 0.0, active = false, config = config)
        }
        assertFalse(engine.isVisible)
        assertEquals(0.0, engine.frame.presence, 1e-6)
    }

    @Test
    fun reducedMotionSnapsPresenceAndFreezesFlowAndHueDrift() {
        val config = VoiceBeamConfig(
            options = RecordingVoiceBeamOptions,
            dark = true,
            cornerRadiusDp = 28.0,
            reducedMotion = true
        )
        val engine = VoiceBeamEngine()
        val first = engine.step(timeSeconds = 0.0, rawInputLevel = 0.6, active = true, config = config)
        val initialLobe0X = first.lobeX[0]
        val initialMatrix = first.colorMatrix.copyOf()

        val later = engine.step(timeSeconds = 0.05, rawInputLevel = 0.6, active = true, config = config)
        assertEquals(1.0, later.presence, 1e-9)
        assertEquals(initialLobe0X, later.lobeX[0], 1e-9)
        for (i in initialMatrix.indices) {
            assertEquals(initialMatrix[i], later.colorMatrix[i], 1e-9)
        }

        val stopped = engine.step(timeSeconds = 0.1, rawInputLevel = 0.0, active = false, config = config)
        assertEquals(0.0, stopped.presence, 1e-9)
        assertFalse(engine.isVisible)
    }

    @Test
    fun wrapXAndEdgeEnvelopePreventLobePopping() {
        val span = VoiceBeamStyle.LOBE_SPAN
        val wrapped = VoiceBeamEngine.wrapX(span + 12.0, span)
        assertEquals(12.0, wrapped, 1e-9)
        assertTrue(VoiceBeamEngine.edgeEnvelope(0.0, span) == 1.0)
        assertTrue(VoiceBeamEngine.edgeEnvelope(span / 2.0, span) < 0.1)
    }

    private fun micConfig(dark: Boolean, reducedMotion: Boolean) = VoiceBeamConfig(
        options = RecordingVoiceBeamOptions,
        dark = dark,
        cornerRadiusDp = DesignTokens.Radius.pill.value.toDouble(),
        reducedMotion = reducedMotion
    )

    /** Two seconds of 30 Hz steps (the editor's poll rate) at one input level. */
    private fun settle(config: VoiceBeamConfig, raw: Double): VoiceBeamFrame {
        val engine = VoiceBeamEngine()
        var t = 0.0
        repeat(60) {
            t += 1.0 / 30.0
            engine.step(timeSeconds = t, rawInputLevel = raw, active = true, config = config)
        }
        return engine.frame
    }

    @Test
    fun startStopRestartLifecycleResetsAndResumesCleanly() {
        val config = VoiceBeamConfig(
            options = RecordingVoiceBeamOptions,
            dark = true,
            cornerRadiusDp = 28.0,
            reducedMotion = false
        )
        val engine = VoiceBeamEngine()
        assertFalse(engine.isVisible)

        var t = 0.0
        repeat(20) {
            t += 1.0 / 60.0
            engine.step(timeSeconds = t, rawInputLevel = 0.7, active = true, config = config)
        }
        assertTrue(engine.isVisible)
        assertTrue(engine.frame.presence > 0.5)

        engine.reset()
        assertFalse(engine.isVisible)
        assertEquals(0.0, engine.frame.presence, 1e-9)
        assertEquals(0.0, engine.frame.level, 1e-9)

        t += 1.0 / 60.0
        engine.step(timeSeconds = t, rawInputLevel = 0.8, active = true, config = config)
        assertTrue(engine.isVisible)
    }
}
