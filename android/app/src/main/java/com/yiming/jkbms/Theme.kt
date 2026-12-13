package com.yiming.jkbms

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

/**
 * 全站色板。dark 由 AppRoot 在每次组合前写入，切换主题时 AppRoot 用 key(dark)
 * 让整棵子树重建，因此这里用普通变量即可，不需要快照状态。
 */
object Jk {
    var dark: Boolean = true

    val bg: Color get() = if (dark) Color(0xFF080B11) else Color(0xFFF1F5FB)
    val bgLift: Color get() = if (dark) Color(0xFF101722) else Color(0xFFFFFFFF)
    val card: Color get() = if (dark) Color(0xFF141B25) else Color(0xFFFAFCFF)
    val cardTop: Color get() = if (dark) Color(0xFF1A2230) else Color(0xFFFFFFFF)
    val hairline: Color get() = if (dark) Color(0x14FFFFFF) else Color(0x140E1826)
    val label: Color get() = if (dark) Color(0xFFF3F6FA) else Color(0xFF0E1826)
    val sub: Color get() = if (dark) Color(0xFF7F8C9E) else Color(0xFF6C7A8D)
    val track: Color get() = if (dark) Color(0xFF2A323E) else Color(0xFFDBE3EF)
    val accent: Color get() = if (dark) Color(0xFF4C8DFF) else Color(0xFF2F6BFF)
    val accentAlt: Color get() = if (dark) Color(0xFF35D0BA) else Color(0xFF0BA894)
    val violet: Color get() = if (dark) Color(0xFF9186FF) else Color(0xFF6B5CE6)
    val gold: Color get() = if (dark) Color(0xFFFFC85C) else Color(0xFFC48800)
    val success: Color get() = if (dark) Color(0xFF2ED573) else Color(0xFF10A15A)
    val warning: Color get() = if (dark) Color(0xFFFFB020) else Color(0xFFCB7C00)
    val danger: Color get() = if (dark) Color(0xFFFF5A5F) else Color(0xFFD93A46)
    val grid: Color get() = if (dark) Color(0x14FFFFFF) else Color(0x120E1826)
    val shimmer: Color get() = if (dark) Color(0x24FFFFFF) else Color(0x1F1B3A5C)

    val backdrop: Brush
        get() = if (dark) {
            Brush.verticalGradient(listOf(Color(0xFF0B1220), Color(0xFF080B11), Color(0xFF07090E)))
        } else {
            Brush.verticalGradient(listOf(Color(0xFFF8FBFF), Color(0xFFF0F4FB), Color(0xFFE7EDF7)))
        }

    fun socColor(soc: Int): Color = when {
        soc >= 60 -> success
        soc >= 30 -> gold
        else -> danger
    }

    fun deltaColor(delta: Double): Color = when {
        delta >= 0.05 -> danger
        delta >= 0.025 -> warning
        else -> success
    }

    fun tempColor(t: Double): Color = when {
        t >= 45 -> danger
        t >= 35 -> warning
        else -> accentAlt
    }

    fun sohColor(soh: Int): Color = when {
        soh >= 90 -> success
        soh >= 80 -> warning
        else -> danger
    }
}

@Composable
fun JkCard(
    title: String? = null,
    trailing: String? = null,
    onClick: (() -> Unit)? = null,
    accent: Color? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && onClick != null) 0.968f else 1f,
        animationSpec = spring(dampingRatio = 0.55f, stiffness = Spring.StiffnessMediumLow),
        label = "cardPress"
    )

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .scale(scale)
            .clip(RoundedCornerShape(22.dp))
            .background(Brush.verticalGradient(listOf(Jk.cardTop, Jk.card)))
            .border(1.dp, accent?.copy(alpha = 0.28f) ?: Jk.hairline, RoundedCornerShape(22.dp))
            .then(
                if (onClick != null) {
                    Modifier.clickable(interactionSource = interaction, indication = null) { onClick() }
                } else Modifier
            )
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        if (title != null) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                    Box(
                        modifier = Modifier
                            .size(3.dp, 13.dp)
                            .background(accent ?: Jk.accent, RoundedCornerShape(2.dp))
                    )
                    Text(title, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Jk.sub)
                }
                if (trailing != null) {
                    Text(trailing, fontSize = 11.sp, color = Jk.sub, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        content()
    }
}

@Composable
fun Revealed(index: Int, content: @Composable () -> Unit) {
    var visible by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(index * 55L)
        visible = true
    }
    val progress by animateFloatAsState(
        targetValue = if (visible) 1f else 0f,
        animationSpec = tween(420),
        label = "reveal"
    )
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .graphicsLayer {
                alpha = progress
                translationY = (1f - progress) * 34f
            }
    ) {
        content()
    }
}

@Composable
fun DialGauge(
    fraction: Float,
    valueText: String,
    unit: String,
    color: Color,
    size: Dp,
    showTicks: Boolean = true
) {
    val animated by animateFloatAsState(
        targetValue = fraction.coerceIn(0f, 1f),
        animationSpec = spring(dampingRatio = 0.62f, stiffness = Spring.StiffnessLow),
        label = "dial"
    )

    Box(modifier = Modifier.size(size), contentAlignment = Alignment.Center) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val stroke = this.size.minDimension * 0.062f
            val radius = (this.size.minDimension - stroke) / 2f
            val topLeft = Offset((this.size.width - radius * 2f) / 2f, (this.size.height - radius * 2f) / 2f)
            val arcSize = Size(radius * 2f, radius * 2f)

            drawArc(
                color = color.copy(alpha = 0.10f),
                startAngle = 150f,
                sweepAngle = 240f * animated,
                useCenter = false,
                topLeft = topLeft,
                size = arcSize,
                style = Stroke(width = stroke * 2.1f, cap = StrokeCap.Round)
            )
            drawArc(
                color = Jk.track,
                startAngle = 150f,
                sweepAngle = 240f,
                useCenter = false,
                topLeft = topLeft,
                size = arcSize,
                style = Stroke(width = stroke, cap = StrokeCap.Round)
            )
            drawArc(
                color = color,
                startAngle = 150f,
                sweepAngle = 240f * animated,
                useCenter = false,
                topLeft = topLeft,
                size = arcSize,
                style = Stroke(width = stroke, cap = StrokeCap.Round)
            )

            val cx = this.size.width / 2f
            val cy = this.size.height / 2f

            if (showTicks) {
                for (i in 0..10) {
                    val angle = Math.toRadians((150f + 24f * i).toDouble())
                    val inner = radius * 0.79f
                    val outer = radius * 0.89f
                    val lit = i <= (animated * 10f)
                    drawLine(
                        color = if (lit) color.copy(alpha = 0.55f) else Jk.track,
                        start = Offset(cx + (cos(angle) * inner).toFloat(), cy + (sin(angle) * inner).toFloat()),
                        end = Offset(cx + (cos(angle) * outer).toFloat(), cy + (sin(angle) * outer).toFloat()),
                        strokeWidth = stroke * 0.26f,
                        cap = StrokeCap.Round
                    )
                }
            }

            val needleAngle = Math.toRadians((150f + 240f * animated).toDouble())
            val length = radius * 0.58f
            drawLine(
                color = color,
                start = Offset(cx, cy),
                end = Offset(cx + (cos(needleAngle) * length).toFloat(), cy + (sin(needleAngle) * length).toFloat()),
                strokeWidth = stroke * 0.38f,
                cap = StrokeCap.Round
            )
            drawCircle(color = Jk.card, radius = stroke * 0.95f, center = Offset(cx, cy))
            drawCircle(color = color, radius = stroke * 0.55f, center = Offset(cx, cy))
        }

        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                text = valueText,
                fontSize = (size.value * 0.165f).sp,
                fontWeight = FontWeight.SemiBold,
                color = Jk.label,
                maxLines = 1
            )
            if (unit.isNotEmpty()) {
                Text(text = unit, fontSize = (size.value * 0.072f).sp, color = Jk.sub)
            }
        }
    }
}

@Composable
fun BatteryBar(fraction: Float, color: Color, height: Dp = 58.dp) {
    val animated by animateFloatAsState(
        targetValue = fraction.coerceIn(0f, 1f),
        animationSpec = spring(dampingRatio = 0.7f, stiffness = Spring.StiffnessLow),
        label = "battery"
    )
    val transition = rememberInfiniteTransition(label = "shimmer")
    val shimmer by transition.animateFloat(
        initialValue = -0.3f,
        targetValue = 1.3f,
        animationSpec = infiniteRepeatable(tween(2600, easing = LinearEasing), RepeatMode.Restart),
        label = "shimmerX"
    )

    Canvas(modifier = Modifier.fillMaxWidth().height(height)) {
        val nubWidth = 6f
        val bodyWidth = size.width - nubWidth - 5f
        val corner = CornerRadius(10f, 10f)

        drawRoundRect(
            color = Jk.track.copy(alpha = 0.55f),
            topLeft = Offset(0f, 0f),
            size = Size(bodyWidth, size.height),
            cornerRadius = corner,
            style = Stroke(width = 2f)
        )
        val nubHeight = size.height * 0.34f
        drawRoundRect(
            color = color.copy(alpha = 0.6f),
            topLeft = Offset(bodyWidth + 3f, (size.height - nubHeight) / 2f),
            size = Size(nubWidth, nubHeight),
            cornerRadius = CornerRadius(3f, 3f)
        )

        val cellWidth = bodyWidth / 100f
        val lit = (animated * 100f).toInt()
        for (i in 0 until 100) {
            val x = i * cellWidth + cellWidth * 0.2f
            val on = i < lit
            drawRect(
                color = if (on) color else Jk.track.copy(alpha = 0.45f),
                topLeft = Offset(x, 7f),
                size = Size(cellWidth * 0.52f, size.height - 14f)
            )
        }

        val sx = bodyWidth * shimmer
        if (lit > 3) {
            drawRect(
                brush = Brush.horizontalGradient(
                    listOf(Color.Transparent, Jk.shimmer, Color.Transparent),
                    startX = sx - 44f,
                    endX = sx + 44f
                ),
                topLeft = Offset(0f, 4f),
                size = Size(bodyWidth, size.height - 8f)
            )
        }
    }
}

@Composable
fun CellBars(cells: List<Double>, minIndex: Int, maxIndex: Int, modifier: Modifier = Modifier) {
    if (cells.isEmpty()) return
    val low = cells.min() - 0.04
    val high = cells.max() + 0.02
    val span = if (high - low < 0.0001) 0.0001 else high - low
    val grow by animateFloatAsState(1f, spring(dampingRatio = 0.65f, stiffness = Spring.StiffnessLow), label = "bars")

    Canvas(modifier = modifier.fillMaxWidth().height(120.dp)) {
        val count = cells.size
        val slot = size.width / count
        val barWidth = slot * 0.6f
        val minHeight = size.height * 0.18f
        for (i in 0 until count) {
            val ratio = ((cells[i] - low) / span).toFloat().coerceIn(0f, 1f)
            val h = (minHeight + (size.height - minHeight) * ratio) * grow
            val x = i * slot + (slot - barWidth) / 2f
            val index = i + 1
            val color = when {
                index == maxIndex -> Jk.danger
                index == minIndex -> Jk.accentAlt
                else -> Jk.accent.copy(alpha = 0.8f)
            }
            drawRoundRect(
                brush = Brush.verticalGradient(listOf(color, color.copy(alpha = 0.35f))),
                topLeft = Offset(x, size.height - h),
                size = Size(barWidth, h),
                cornerRadius = CornerRadius(barWidth * 0.4f, barWidth * 0.4f)
            )
        }
    }
}

@Composable
fun MetricCell(title: String, value: String, color: Color = Jk.label) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Jk.bg.copy(alpha = 0.55f))
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(title, fontSize = 10.sp, color = Jk.sub, maxLines = 1)
        Text(value, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
fun StateChip(title: String, active: Boolean, activeColor: Color = Jk.success) {
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(14.dp))
            .background(if (active) activeColor.copy(alpha = 0.14f) else Jk.bg.copy(alpha = 0.55f))
            .border(1.dp, if (active) activeColor.copy(alpha = 0.35f) else Jk.hairline, RoundedCornerShape(14.dp))
            .padding(horizontal = 11.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Box(
            modifier = Modifier
                .size(6.dp)
                .background(if (active) activeColor else Jk.track, RoundedCornerShape(3.dp))
        )
        Text(title, fontSize = 11.sp, color = if (active) Jk.label else Jk.sub)
    }
}

@Composable
fun FlowStripes(active: Boolean, reverse: Boolean, color: Color, modifier: Modifier = Modifier) {
    val transition = rememberInfiniteTransition(label = "flow")
    val phase by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(900, easing = LinearEasing), RepeatMode.Restart),
        label = "flowPhase"
    )

    Canvas(modifier = modifier) {
        val gap = 15f
        val y = size.height / 2f
        val baseAlpha = if (active) 0.85f else 0.16f
        val offset = phase * gap
        var x = if (reverse) size.width + gap - offset else -gap + offset
        var steps = 0
        while (steps < 90) {
            steps += 1
            if (x > size.width + gap || x < -gap * 2f) break
            val t = (x / size.width).coerceIn(0f, 1f)
            val alpha = baseAlpha * (0.35f + 0.65f * t)
            val path = Path()
            if (reverse) {
                path.moveTo(x, y - 5f)
                path.lineTo(x - 5f, y)
                path.lineTo(x, y + 5f)
            } else {
                path.moveTo(x, y - 5f)
                path.lineTo(x + 5f, y)
                path.lineTo(x, y + 5f)
            }
            drawPath(path, color = color.copy(alpha = alpha), style = Stroke(width = 2.2f, cap = StrokeCap.Round))
            x += if (reverse) -gap else gap
        }
    }
}

@Composable
fun PulseDot(color: Color, size: Dp = 18.dp) {
    val transition = rememberInfiniteTransition(label = "pulse")
    val progress by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(1700, easing = LinearEasing), RepeatMode.Restart),
        label = "pulseProgress"
    )

    Canvas(modifier = Modifier.size(size)) {
        val minSide = this.size.minDimension
        val base = minSide * 0.32f
        val radius = base + (minSide * 0.5f - base) * progress
        drawCircle(color = color.copy(alpha = 0.30f * (1f - progress)), radius = radius)
        drawCircle(color = color, radius = base)
    }
}

@Composable
fun DialTile(
    title: String,
    valueText: String,
    unit: String,
    fraction: Float,
    color: Color,
    caption: String,
    onClick: (() -> Unit)? = null
) {
    JkCard(onClick = onClick) {
        Text(title, fontSize = 12.sp, color = Jk.sub)
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
            DialGauge(fraction = fraction, valueText = valueText, unit = unit, color = color, size = 112.dp)
        }
        Text(caption, fontSize = 10.sp, color = Jk.sub, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
fun Sparkline(values: List<Float>, color: Color, modifier: Modifier = Modifier, height: Dp = 40.dp) {
    Canvas(modifier = modifier.fillMaxWidth().height(height)) {
        if (values.size < 2) return@Canvas
        val minV = values.min()
        val maxV = values.max()
        val span = if (maxV - minV < 0.0001f) 1f else maxV - minV
        val stepX = size.width / (values.size - 1)
        val path = Path()
        values.forEachIndexed { i, v ->
            val x = i * stepX
            val y = size.height - ((v - minV) / span) * size.height
            if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
        }
        drawPath(path, color = color, style = Stroke(width = 2.2f, cap = StrokeCap.Round))
    }
}

@Composable
fun DashedDivider(modifier: Modifier = Modifier) {
    Canvas(modifier = modifier.fillMaxWidth().height(1.dp)) {
        drawLine(
            color = Jk.hairline,
            start = Offset(0f, 0f),
            end = Offset(size.width, 0f),
            strokeWidth = 1f,
            pathEffect = PathEffect.dashPathEffect(floatArrayOf(6f, 6f), 0f)
        )
    }
}

@Composable
fun rememberTap(): () -> Unit {
    val haptics = LocalHapticFeedback.current
    return {
        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
    }
}

fun deltaDeviation(cells: List<Double>): Int {
    if (cells.isEmpty()) return 0
    val avg = cells.average()
    return cells.count { abs(it - avg) >= 0.02 }
}
