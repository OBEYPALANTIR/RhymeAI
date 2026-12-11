package com.rhymeai.app.ui.motion

import androidx.compose.ui.unit.dp
import com.rhymeai.app.ui.theme.DesignTokens
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class VoiceBeamEffectTest {

    @Test
    fun micPillOptionsPinExactStudioTuning() {
        assertEquals(0.095, MicPillVoiceBeamOptions.attack, 1e-9)
        assertEquals(0.39, MicPillVoiceBeamOptions.strength!!, 1e-9)
        assertEquals(1.25, MicPillVoiceBeamOptions.scale!!, 1e-9)
    }

    @Test
    fun voiceBeamCornerRadiusMatchesTheCircularMicHost() {
        val chrome = DesignTokens.EditorChrome
        assertEquals(56.dp, chrome.fabSize)
        assertEquals(chrome.fabSize, chrome.micCornerRadius * 2)
    }

    @Test
    fun configAppliesScaleToGeometryAndPreservesThemeDefaults() {
        val darkConfig = VoiceBeamConfig(
            options = MicPillVoiceBeamOptions,
            dark = true,
            cornerRadiusDp = DesignTokens.EditorChrome.micCornerRadius.value.toDouble(),
            reducedMotion = false
        )
        assertEquals(0.39, darkConfig.strength, 1e-9)
        assertEquals(60.0, darkConfig.g.flow, 1e-9)
        assertEquals(75.0, darkConfig.g.bend, 1e-9)
        assertEquals(2.15 * 1.25, darkConfig.g.bandWidth, 1e-9)
        assertEquals(0.0, darkConfig.g.coreLight, 1e-9)

        val lightConfig = VoiceBeamConfig(
            options = MicPillVoiceBeamOptions,
            dark = false,
            cornerRadiusDp = DesignTokens.EditorChrome.micCornerRadius.value.toDouble(),
            reducedMotion = false
        )
        assertEquals(0.39, lightConfig.strength, 1e-9)
        assertEquals(1.8, lightConfig.g.coreLight, 1e-9)
        assertEquals(1.7, lightConfig.g.bandStrength, 1e-9)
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
            options = MicPillVoiceBeamOptions,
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
            options = MicPillVoiceBeamOptions,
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
            options = MicPillVoiceBeamOptions,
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

    @Test
    fun startStopRestartLifecycleResetsAndResumesCleanly() {
        val config = VoiceBeamConfig(
            options = MicPillVoiceBeamOptions,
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
