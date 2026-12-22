package com.rhymeai.app.ui.motion

import android.graphics.RuntimeShader
import android.os.Build
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.dp
import androidx.annotation.RequiresApi
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

data class RewriteHighlightState(
    val range: TextRange?,
    val isLoading: Boolean = false,
    val isError: Boolean = false,
    val isPunchUp: Boolean = false,
    val hasPreview: Boolean = false
) {
    internal val showsGradientFloor: Boolean
        get() = range != null && isLoading && !isError && !isPunchUp
}

data class RewriteHighlightColors(
    val fill: Color,
    val stroke: Color,
    val isDark: Boolean = false
)

/**
 * Pure deterministic geometry and motion math for the Gradient Floor loading
 * highlight: two softly blurred, counter-drifting, morphing colour lobes
 * glowing upward from the bottom edge of each selected lyric line
 * (#0073FF floor -> #FF0055 mid -> #FF7700 crest, 3.0 s morph loop).
 */
object RewriteGradientFloorMath {
    const val LOOP_DURATION_SECONDS: Double = 3.0
    const val STABLE_PROGRESS: Float = 0.22f

    val CREST_COLOR: Color = Color(0xFFFF7700)
    val MID_COLOR: Color = Color(0xFFFF0055)
    val FLOOR_COLOR: Color = Color(0xFF0073FF)

    const val LIGHT_INTENSITY: Float = 0.56f
    const val DARK_INTENSITY: Float = 0.68f
    const val LOADING_BASE_FILL_MULTIPLIER: Float = 0.55f

    data class FloorLobe(
        val centerX: Float,
        val centerY: Float,
        val radiusX: Float,
        val radiusY: Float
    )

    data class GradientFloorFrame(
        val primary: FloorLobe,
        val secondary: FloorLobe
    )

    fun advancedProgress(from: Float, elapsedSeconds: Double): Float {
        if (elapsedSeconds <= 0.0) return normalize(from)
        return normalize((from + elapsedSeconds / LOOP_DURATION_SECONDS).toFloat())
    }

    fun normalize(progress: Float): Float {
        val mod = progress % 1f
        return if (mod < 0f) mod + 1f else mod
    }

    fun intensity(isDark: Boolean): Float = if (isDark) DARK_INTENSITY else LIGHT_INTENSITY

    fun frame(progress: Float): GradientFloorFrame {
        val p = normalize(progress)
        val tau = (2.0 * PI).toFloat()
        val angle = tau * p
        val primary = FloorLobe(
            centerX = 0.50f + 0.24f * sin(angle),
            centerY = 1.06f,
            radiusX = 0.62f + 0.12f * cos(angle),
            radiusY = 0.72f + 0.14f * sin(angle + 0.8f)
        )
        val secondary = FloorLobe(
            centerX = 0.50f - 0.26f * sin(angle + 0.7f),
            centerY = 1.04f,
            radiusX = 0.54f + 0.14f * sin(2f * angle + 0.4f),
            radiusY = 0.64f + 0.14f * cos(angle - 0.5f)
        )
        return GradientFloorFrame(primary = primary, secondary = secondary)
    }

    fun lineSelectionOffsetRanges(
        start: Int,
        end: Int,
        textLength: Int,
        lineForOffset: (Int) -> Int,
        lineStart: (Int) -> Int,
        lineEnd: (Int) -> Int
    ): List<IntRange> {
        val clampedStart = start.coerceIn(0, textLength)
        val clampedEnd = end.coerceIn(0, textLength)
        if (clampedStart >= clampedEnd) return emptyList()

        val firstLine = lineForOffset(clampedStart)
        val lastLine = lineForOffset((clampedEnd - 1).coerceAtLeast(clampedStart))
        val ranges = ArrayList<IntRange>(lastLine - firstLine + 1)
        for (line in firstLine..lastLine) {
            val lStart = maxOf(clampedStart, lineStart(line))
            val lEnd = minOf(clampedEnd, lineEnd(line))
            if (lStart < lEnd) {
                ranges.add(lStart until lEnd)
            }
        }
        return ranges
    }

    fun lineSelectionRects(
        layout: TextLayoutResult,
        start: Int,
        end: Int,
        horizontalPadPx: Float,
        verticalPadPx: Float
    ): List<Rect> {
        val textLength = layout.layoutInput.text.text.length
        val lineRanges = lineSelectionOffsetRanges(
            start = start,
            end = end,
            textLength = textLength,
            lineForOffset = layout::getLineForOffset,
            lineStart = layout::getLineStart,
            lineEnd = { line -> layout.getLineEnd(line, visibleEnd = true) }
        )
        val rects = ArrayList<Rect>(lineRanges.size)
        for (range in lineRanges) {
            val bounds = layout.getPathForRange(range.first, range.last + 1).getBounds()
            if (bounds.width <= 0f || bounds.height <= 0f) continue
            rects.add(
                Rect(
                    left = bounds.left - horizontalPadPx,
                    top = bounds.top - verticalPadPx,
                    right = bounds.right + horizontalPadPx,
                    bottom = bounds.bottom + verticalPadPx
                )
            )
        }
        return rects
    }
}

object PunchUpPlasmaMath {
    const val CONSUME_SECONDS = 0.38f
    const val EMERGE_SECONDS = 0.48f
    const val LOOP_SECONDS = 2.4f
    private val tau = (2 * PI).toFloat()

    enum class Phase { IDLE, CONSUME, EMERGE }

    data class Frame(
        val coverage: Float,
        val reveal: Float,
        val opacity: Float,
        val angle: Float
    )

    fun phase(previous: Phase, state: RewriteHighlightState): Phase = when {
        state.range == null || state.isError || !state.isPunchUp -> Phase.IDLE
        state.isLoading -> Phase.CONSUME
        state.hasPreview && previous != Phase.IDLE -> Phase.EMERGE
        else -> Phase.IDLE
    }

    fun frame(phase: Phase, elapsed: Float, churn: Float, reducedMotion: Boolean): Frame? {
        if (phase == Phase.IDLE) return null
        if (reducedMotion) {
            return if (phase == Phase.CONSUME) Frame(1f, 0f, 0.44f, tau * 0.2f) else null
        }
        val angle = tau * ((churn % LOOP_SECONDS) / LOOP_SECONDS)
        if (phase == Phase.CONSUME) {
            val remaining = 1f - (elapsed / CONSUME_SECONDS).coerceIn(0f, 1f)
            val coverage = 1f - remaining * remaining * remaining
            return Frame(coverage, 0f, coverage, angle)
        }

        // Hold the replacement behind the plasma briefly, then open from its center.
        val t = (elapsed / EMERGE_SECONDS).coerceIn(0f, 1f)
        val parting = ((t - 0.10f) / 0.90f).coerceIn(0f, 1f)
        val reveal = parting * parting * (3f - 2f * parting)
        return Frame(1f, reveal, 1f - parting * parting, angle)
    }
}

@Composable
internal fun rememberPunchUpPlasmaPhase(state: RewriteHighlightState): PunchUpPlasmaMath.Phase {
    val previous = remember { mutableStateOf(PunchUpPlasmaMath.Phase.IDLE) }
    val phase = PunchUpPlasmaMath.phase(previous.value, state)
    SideEffect { previous.value = phase }
    return phase
}

@Composable
internal fun rememberPunchUpPlasmaFrame(
    phase: PunchUpPlasmaMath.Phase,
    animationsEnabled: Boolean,
    layoutReady: Boolean
): State<PunchUpPlasmaMath.Frame?> {
    val lifecycleState by LocalLifecycleOwner.current.lifecycle.currentStateFlow.collectAsState()
    val started = lifecycleState.isAtLeast(Lifecycle.State.STARTED)
    val animating = animationsEnabled && started
    val elapsed = remember(phase) { mutableFloatStateOf(0f) }
    val churn = remember { mutableFloatStateOf(0f) }
    val frame = remember(phase, animating) {
        val initial = PunchUpPlasmaMath.frame(phase, elapsed.floatValue, churn.floatValue, reducedMotion = !animating)
        mutableStateOf(initial?.takeUnless { phase == PunchUpPlasmaMath.Phase.EMERGE && it.opacity == 0f })
    }
    LaunchedEffect(phase, animating, layoutReady) {
        if (!animating && phase == PunchUpPlasmaMath.Phase.EMERGE) {
            elapsed.floatValue = PunchUpPlasmaMath.EMERGE_SECONDS
        }
        if (!animating || !layoutReady || phase == PunchUpPlasmaMath.Phase.IDLE) return@LaunchedEffect
        if (phase == PunchUpPlasmaMath.Phase.CONSUME && elapsed.floatValue == 0f) {
            churn.floatValue = 0f
        }
        var lastNanos = withFrameNanos { it }
        while (true) {
            if (phase == PunchUpPlasmaMath.Phase.EMERGE && elapsed.floatValue >= PunchUpPlasmaMath.EMERGE_SECONDS) {
                frame.value = null
                break
            }
            withFrameNanos { now ->
                val dt = ((now - lastNanos) / 1_000_000_000f).coerceIn(0f, 0.1f)
                val duration = if (phase == PunchUpPlasmaMath.Phase.CONSUME) {
                    PunchUpPlasmaMath.CONSUME_SECONDS
                } else {
                    PunchUpPlasmaMath.EMERGE_SECONDS
                }
                elapsed.floatValue = (elapsed.floatValue + dt).coerceAtMost(duration)
                churn.floatValue = (churn.floatValue + dt) % PunchUpPlasmaMath.LOOP_SECONDS
                frame.value = PunchUpPlasmaMath.frame(phase, elapsed.floatValue, churn.floatValue, reducedMotion = false)
                lastNanos = now
            }
        }
    }
    return frame
}

private const val PUNCH_UP_PLASMA_AGSL = """
uniform float4 uRect;
uniform float4 uFrame;
uniform float uDark;

half3 rainbow(float t) {
    half3 cyan = half3(0.0, 0.8314, 1.0);
    half3 blue = half3(0.1608, 0.4745, 1.0);
    half3 violet = half3(0.6157, 0.3059, 0.8667);
    half3 pink = half3(1.0, 0.0, 0.4314);
    half3 coral = half3(1.0, 0.4667, 0.0);
    half3 gold = half3(1.0, 0.8196, 0.4);
    if (t < 1.0) return mix(cyan, blue, half(t));
    if (t < 2.0) return mix(blue, violet, half(t - 1.0));
    if (t < 3.0) return mix(violet, pink, half(t - 2.0));
    if (t < 4.0) return mix(pink, coral, half(t - 3.0));
    if (t < 5.0) return mix(coral, gold, half(t - 4.0));
    return mix(gold, cyan, half(t - 5.0));
}

half4 main(float2 xy) {
    float2 uv = (xy - uRect.xy) / max(uRect.zw, float2(1.0));
    float angle = uFrame.w;
    float fold = sin(uv.x * 11.0 + uv.y * 5.0 - angle);
    float billow = cos(uv.y * 8.0 - uv.x * 7.0 + 2.0 * angle + fold);
    float radialDist = abs(uv.x - 0.5) * 2.0;
    float edge = radialDist + 0.10 * fold * (1.0 - uFrame.x);
    float consume = 1.0 - smoothstep(uFrame.x - 0.14, uFrame.x, edge);
    consume = mix(consume, 1.0, smoothstep(0.88, 1.0, uFrame.x));
    float gap = uFrame.y * 1.20;
    float rim = radialDist - gap + 0.11 * billow * uFrame.y;
    float parting = mix(1.0, smoothstep(-0.08, 0.15, rim), smoothstep(0.0, 0.16, uFrame.y));
    float wisps = exp(-abs(rim) * 21.0) * pow(0.5 + 0.5 * fold, 4.0) * uFrame.y;
    float hue = fract(uv.x + 0.15 * uv.y + fold * 0.16 + billow * 0.13 + sin(angle) * 0.13);
    half3 rgb = rainbow(hue * 6.0);
    rgb *= half(mix(0.83, 1.0, uDark));
    rgb = mix(rgb, half3(1.0), half(max(wisps, 0.15 * pow(0.5 + 0.5 * billow, 4.0))));
    float alpha = clamp(consume * (parting + wisps * 0.55) * uFrame.z, 0.0, 1.0);
    return half4(rgb * half(alpha), half(alpha));
}
"""

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private class PunchUpPlasmaShader {
    private val shader = RuntimeShader(PUNCH_UP_PLASMA_AGSL)
    private val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)

    fun draw(canvas: android.graphics.Canvas, rect: Rect, corner: Float, frame: PunchUpPlasmaMath.Frame, dark: Boolean) {
        shader.setFloatUniform("uRect", rect.left, rect.top, rect.width, rect.height)
        shader.setFloatUniform("uFrame", frame.coverage, frame.reveal, frame.opacity, frame.angle)
        shader.setFloatUniform("uDark", if (dark) 1f else 0f)
        paint.shader = shader
        canvas.drawRoundRect(rect.left, rect.top, rect.right, rect.bottom, corner, corner, paint)
    }
}

private val punchUpPalette = listOf(
    Color(0xFF00D4FF), Color(0xFF2979FF), Color(0xFF9D4EDD),
    Color(0xFFFF006E), Color(0xFFFF7700), Color(0xFFFFD166)
)

private fun DrawScope.drawCanvasPunchUpPlasma(
    rect: Rect,
    path: Path,
    frame: PunchUpPlasmaMath.Frame,
    dark: Boolean
) {
    val radius = rect.width * frame.coverage / 2f
    val gap = rect.width * frame.reveal * 0.58f
    val colorGain = if (dark) 1f else 0.83f
    val wash = Brush.horizontalGradient(
        colors = listOf(punchUpPalette[1], punchUpPalette[2], punchUpPalette[4]).map {
            Color(it.red * colorGain, it.green * colorGain, it.blue * colorGain)
        },
        startX = rect.left,
        endX = rect.right
    )
    clipPath(path) {
        for (direction in listOf(-1, 1)) {
            val outerEdge = rect.center.x + direction * radius
            val innerEdge = rect.center.x + direction * gap
            if (gap >= radius) continue
            clipRect(minOf(outerEdge, innerEdge), rect.top, maxOf(outerEdge, innerEdge), rect.bottom) {
                drawRect(wash, rect.topLeft, rect.size, alpha = frame.opacity)
                for (index in punchUpPalette.indices) {
                    val phase = frame.angle + index * 1.7f
                    val x = (index + 0.5f) / punchUpPalette.size - 0.5f
                    val centerX = 0.5f + x + 0.14f * sin(phase) + direction * frame.reveal * 0.26f
                    val lobe = RewriteGradientFloorMath.FloorLobe(
                        centerX = centerX,
                        centerY = 0.5f + 0.36f * cos(phase),
                        radiusX = 0.24f - 0.12f * frame.reveal,
                        radiusY = 0.73f - 0.37f * frame.reveal
                    )
                    val color = punchUpPalette[index]
                    drawEllipticalLobe(
                        rect, lobe,
                        innerColor = color.copy(alpha = frame.opacity * 0.85f),
                        midColor = color.copy(alpha = frame.opacity * 0.44f),
                        outerColor = color.copy(alpha = 0f)
                    )
                }
            }
        }
    }
}

private const val GRADIENT_FLOOR_AGSL = """
uniform float4 uRect;
uniform float4 uLobe1;
uniform float4 uLobe2;
uniform float uIntensity;

half3 floorRamp(float d) {
    half3 blue = half3(0.0, 0.451, 1.0);
    half3 magenta = half3(1.0, 0.0, 0.333);
    half3 orange = half3(1.0, 0.467, 0.0);
    float t1 = smoothstep(0.0, 0.46, d);
    float t2 = smoothstep(0.42, 0.88, d);
    half3 col = mix(blue, magenta, half(t1));
    return mix(col, orange, half(t2));
}

half4 main(float2 fragCoord) {
    float2 uv = (fragCoord - uRect.xy) / max(uRect.zw, float2(1.0));
    float2 d1 = (uv - uLobe1.xy) / max(uLobe1.zw, float2(0.01));
    float2 d2 = (uv - uLobe2.xy) / max(uLobe2.zw, float2(0.01));
    float r1 = length(d1);
    float r2 = length(d2);

    float w1 = exp(-r1 * r1 * 2.15) * (1.0 - smoothstep(0.15, 1.35, r1));
    float w2 = exp(-r2 * r2 * 2.35) * (1.0 - smoothstep(0.15, 1.35, r2));

    float floorDist = max(0.0, 1.0 - uv.y);
    float wash = exp(-floorDist * floorDist * 6.5) * 0.42;

    half3 c1 = floorRamp(clamp(r1 * 0.85, 0.0, 1.0));
    half3 c2 = floorRamp(clamp(r2 * 0.90, 0.0, 1.0));
    half3 cWash = floorRamp(clamp(floorDist * 1.45, 0.0, 1.0));

    float totalW = w1 + w2 * 0.82 + wash;
    half3 rgb = (c1 * half(w1) + c2 * half(w2 * 0.82) + cWash * half(wash)) / half(max(totalW, 0.0001));

    float upwardMask = smoothstep(0.02, 0.82, uv.y);
    float alpha = clamp(totalW * uIntensity * (0.28 + 0.72 * upwardMask), 0.0, uIntensity);
    return half4(rgb * half(alpha), half(alpha));
}
"""

/**
 * Ticks a 0..1 loop phase only while a rewrite is actively loading, animations
 * are enabled, and the host lifecycle is RESUMED. Reading the returned State
 * inside `onDrawWithContent` invalidates draw only (zero recompositions).
 */
@Composable
fun rememberRewriteGradientFloorProgress(
    active: Boolean,
    animationsEnabled: Boolean
): State<Float> {
    val progress = remember { mutableFloatStateOf(RewriteGradientFloorMath.STABLE_PROGRESS) }
    val lifecycleOwner = LocalLifecycleOwner.current
    val lifecycleState by lifecycleOwner.lifecycle.currentStateFlow.collectAsState()
    val isResumed = lifecycleState.isAtLeast(Lifecycle.State.RESUMED)
    val running = active && animationsEnabled && isResumed

    LaunchedEffect(running, active) {
        if (!active) {
            progress.floatValue = RewriteGradientFloorMath.STABLE_PROGRESS
            return@LaunchedEffect
        }
        if (!running) {
            progress.floatValue = RewriteGradientFloorMath.STABLE_PROGRESS
            return@LaunchedEffect
        }
        var lastNanos = 0L
        while (true) {
            withFrameNanos { nowNanos ->
                if (lastNanos != 0L) {
                    val dt = ((nowNanos - lastNanos) / 1_000_000_000.0).coerceIn(0.0, 0.1)
                    progress.floatValue = RewriteGradientFloorMath.advancedProgress(progress.floatValue, dt)
                }
                lastNanos = nowNanos
            }
        }
    }
    return progress
}

fun Modifier.rewriteLoadingHighlight(
    textLayoutResult: TextLayoutResult?,
    state: RewriteHighlightState,
    colors: RewriteHighlightColors,
    progressState: State<Float>? = null,
    plasmaState: State<PunchUpPlasmaMath.Frame?>? = null,
    fallbackTextLayoutResult: TextLayoutResult? = null
): Modifier {
    val range = state.range ?: return this

    return drawWithCache {
        val layout = textLayoutResult ?: fallbackTextLayoutResult
        val textLength = layout?.layoutInput?.text?.text?.length ?: 0
        val start = range.min.coerceIn(0, textLength)
        val end = range.max.coerceIn(0, textLength)
        if (layout == null || start >= end) {
            onDrawWithContent { drawContent() }
        } else {
            val hPad = 3.dp.toPx()
            val vPad = 2.dp.toPx()
            val cornerPx = 6.dp.toPx()
            val strokePx = 1.dp.toPx()
            val rects = RewriteGradientFloorMath.lineSelectionRects(layout, start, end, hPad, vPad)
            val cornerRadius = CornerRadius(cornerPx, cornerPx)
            val clipPaths = rects.map { rect ->
                Path().apply { addRoundRect(RoundRect(rect, cornerRadius)) }
            }
            // Allocate per-line RuntimeShaders only while actively loading so plain
            // pending selections never compile shaders, and multi-line loading boxes
            // never alias uRect uniforms inside a single RecordingCanvas.
            val showFloor = state.showsGradientFloor
            val plasmaShaders = if (state.isPunchUp && !state.isError && plasmaState != null &&
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
            ) {
                List(rects.size) { lazy(LazyThreadSafetyMode.NONE) { PunchUpPlasmaShader() } }
            } else {
                emptyList()
            }
            val lineShaders = if (showFloor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                List(rects.size) { RuntimeShader(GRADIENT_FLOOR_AGSL) }
            } else {
                emptyList()
            }
            val linePaints = if (showFloor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                List(rects.size) { index ->
                    android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                        shader = lineShaders[index]
                    }
                }
            } else {
                emptyList()
            }

            onDrawWithContent {
                val baseFill = if (showFloor) {
                    colors.fill.copy(alpha = colors.fill.alpha * RewriteGradientFloorMath.LOADING_BASE_FILL_MULTIPLIER)
                } else {
                    colors.fill
                }
                val floorFrame = if (showFloor) {
                    RewriteGradientFloorMath.frame(progressState?.value ?: RewriteGradientFloorMath.STABLE_PROGRESS)
                } else {
                    null
                }
                val intensity = RewriteGradientFloorMath.intensity(colors.isDark)

                for (index in rects.indices) {
                    val rect = rects[index]
                    val path = clipPaths[index]
                    drawRoundRect(
                        color = baseFill,
                        topLeft = rect.topLeft,
                        size = rect.size,
                        cornerRadius = cornerRadius
                    )
                    if (floorFrame != null) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && index < lineShaders.size) {
                            val shader = lineShaders[index]
                            shader.setFloatUniform("uRect", rect.left, rect.top, rect.width, rect.height)
                            shader.setFloatUniform(
                                "uLobe1",
                                floorFrame.primary.centerX,
                                floorFrame.primary.centerY,
                                floorFrame.primary.radiusX,
                                floorFrame.primary.radiusY
                            )
                            shader.setFloatUniform(
                                "uLobe2",
                                floorFrame.secondary.centerX,
                                floorFrame.secondary.centerY,
                                floorFrame.secondary.radiusX,
                                floorFrame.secondary.radiusY
                            )
                            shader.setFloatUniform("uIntensity", intensity)
                            linePaints[index].shader = shader
                            drawContext.canvas.nativeCanvas.drawRoundRect(
                                rect.left,
                                rect.top,
                                rect.right,
                                rect.bottom,
                                cornerPx,
                                cornerPx,
                                linePaints[index]
                            )
                        } else {
                            drawCanvasGradientFloorFallback(
                                rect = rect,
                                clipPath = path,
                                frame = floorFrame,
                                intensity = intensity
                            )
                        }
                    }
                    drawRoundRect(
                        color = colors.stroke,
                        topLeft = rect.topLeft,
                        size = rect.size,
                        cornerRadius = cornerRadius,
                        style = Stroke(width = strokePx)
                    )
                }
                drawContent()

                val plasma = if (state.isPunchUp && !state.isError) plasmaState?.value else null
                if (plasma != null && plasma.opacity > 0f) {
                    val canvas = drawContext.canvas.nativeCanvas
                    for (index in rects.indices) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            canvas.isHardwareAccelerated && index < plasmaShaders.size
                        ) {
                            plasmaShaders[index].value.draw(canvas, rects[index], cornerPx, plasma, colors.isDark)
                        } else {
                            drawCanvasPunchUpPlasma(rects[index], clipPaths[index], plasma, colors.isDark)
                        }
                    }
                }
            }
        }
    }
}

internal fun DrawScope.drawCanvasGradientFloorFallback(
    rect: Rect,
    clipPath: Path,
    frame: RewriteGradientFloorMath.GradientFloorFrame,
    intensity: Float
) {
    clipPath(clipPath) {
        // 3-stop bottom linear floor wash tying both morphing lobes together.
        drawRect(
            brush = Brush.verticalGradient(
                0.22f to RewriteGradientFloorMath.CREST_COLOR.copy(alpha = 0f),
                0.68f to RewriteGradientFloorMath.MID_COLOR.copy(alpha = intensity * 0.34f),
                1.0f to RewriteGradientFloorMath.FLOOR_COLOR.copy(alpha = intensity * 0.46f),
                startY = rect.top,
                endY = rect.bottom
            ),
            topLeft = rect.topLeft,
            size = rect.size
        )
        drawEllipticalLobe(
            rect = rect,
            lobe = frame.primary,
            innerColor = RewriteGradientFloorMath.FLOOR_COLOR.copy(alpha = intensity * 0.85f),
            midColor = RewriteGradientFloorMath.MID_COLOR.copy(alpha = intensity * 0.68f),
            outerColor = RewriteGradientFloorMath.CREST_COLOR.copy(alpha = 0f)
        )
        drawEllipticalLobe(
            rect = rect,
            lobe = frame.secondary,
            innerColor = RewriteGradientFloorMath.MID_COLOR.copy(alpha = intensity * 0.68f),
            midColor = RewriteGradientFloorMath.CREST_COLOR.copy(alpha = intensity * 0.44f),
            outerColor = RewriteGradientFloorMath.CREST_COLOR.copy(alpha = 0f)
        )
    }
}

private fun DrawScope.drawEllipticalLobe(
    rect: Rect,
    lobe: RewriteGradientFloorMath.FloorLobe,
    innerColor: Color,
    midColor: Color,
    outerColor: Color
) {
    val cx = rect.left + rect.width * lobe.centerX
    val cy = rect.top + rect.height * lobe.centerY
    val rx = (rect.width * lobe.radiusX).coerceAtLeast(1f)
    val ry = (rect.height * lobe.radiusY).coerceAtLeast(1f)
    val baseRadius = maxOf(rx, ry)
    withTransform({
        translate(left = cx, top = cy)
        scale(scaleX = rx / baseRadius, scaleY = ry / baseRadius, pivot = Offset.Zero)
    }) {
        drawCircle(
            brush = Brush.radialGradient(
                0.0f to innerColor,
                0.50f to midColor,
                1.0f to outerColor,
                center = Offset.Zero,
                radius = baseRadius
            ),
            radius = baseRadius,
            center = Offset.Zero
        )
    }
}
