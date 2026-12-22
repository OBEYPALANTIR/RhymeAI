package com.rhymeai.app.service

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * Pure-function tests for [VoiceMemoService.normalizeAmplitude], which maps
 * MediaRecorder's linear peak (0..32767) through -60..0 dB into 0..1 to drive
 * the editor mic pill VoiceBeam effect.
 */
class AmplitudeNormalizationTest {

    @Test
    fun zeroInputNormalizesToZero() {
        assertEquals(0f, VoiceMemoService.normalizeAmplitude(0))
    }

    @Test
    fun maxInputNormalizesToOne() {
        assertEquals(1f, VoiceMemoService.normalizeAmplitude(32767))
    }

    @Test
    fun midpointNormalizesCorrectly() {
        val result = VoiceMemoService.normalizeAmplitude(16383)
        assertTrue(result in 0.89f..0.91f, "Expected ~0.90 but was $result")
    }

    @Test
    fun lowLevelSignalIsPerceptuallyLifted() {
        val result = VoiceMemoService.normalizeAmplitude(327)
        assertTrue(result > 0.25f, "Expected low-level speech to lift visibly but was $result")
    }

    @Test
    fun negativeInputClampedToZero() {
        assertEquals(0f, VoiceMemoService.normalizeAmplitude(-1))
    }

    @Test
    fun overMaxInputClampedToOne() {
        assertEquals(1f, VoiceMemoService.normalizeAmplitude(65535))
    }
}
