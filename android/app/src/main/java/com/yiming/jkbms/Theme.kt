package com.yiming.jkbms

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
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
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

object Jk {
    val bg = Color(0xFF0F1113)
    val card = Color(0xFF1C1F24)
    val label = Color(0xFFF1F3F6)
    val sub = Color(0xFF8B929C)
    val track = Color(0xFF2E333A)
    val accent = Color(0xFF3B82F6)
    val accentAlt = Color(0xFF4ECDC4)
    val success = Color(0xFF34C759)
    val warning = Color(0xFFFF9F0A)
    val danger = Color(0xFFFF453A)

    fun socColor(soc: Int): Color = when {
        soc >= 60 -> success
        soc >= 30 -> Color(0xFFFFD60A)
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
        else -> success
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
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(Jk.card, RoundedCornerShape(16.dp))
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        if (title != null) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(title, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Jk.sub)
                if (trailing != null) {
                    Text(trailing, fontSize = 11.sp, color = Jk.sub, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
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
        animationSpec = tween(durationMillis = 220),
        label = "dial"
    )

    Box(modifier = Modifier.size(size), contentAlignment = Alignment.Center) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val stroke = this.size.minDimension * 0.065f
            val radius = (this.size.minDimension - stroke) / 2f
            val topLeft = Offset((this.size.width - radius * 2f) / 2f, (this.size.height - radius * 2f) / 2f)
            val arcSize = Size(radius * 2f, radius * 2f)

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
                    val inner = radius * 0.80f
                    val outer = radius * 0.90f
                    drawLine(
                        color = Jk.track,
                        start = Offset(cx + (cos(angle) * inner).toFloat(), cy + (sin(angle) * inner).toFloat()),
                        end = Offset(cx + (cos(angle) * outer).toFloat(), cy + (sin(angle) * outer).toFloat()),
                        strokeWidth = stroke * 0.28f,
                        cap = StrokeCap.Round
                    )
                }
            }

            val needleAngle = Math.toRadians((150f + 240f * animated).toDouble())
            val length = radius * 0.60f
            drawLine(
                color = color,
                start = Offset(cx, cy),
                end = Offset(cx + (cos(needleAngle) * length).toFloat(), cy + (sin(needleAngle) * length).toFloat()),
                strokeWidth = stroke * 0.42f,
                cap = StrokeCap.Round
            )
            drawCircle(color = Jk.card, radius = stroke * 0.85f, center = Offset(cx, cy))
            drawCircle(color = color, radius = stroke * 0.65f, center = Offset(cx, cy))
        }

        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                text = valueText,
                fontSize = (size.value * 0.17f).sp,
                fontWeight = FontWeight.Bold,
                color = Jk.label,
                maxLines = 1
            )
            if (unit.isNotEmpty()) {
                Text(text = unit, fontSize = (size.value * 0.075f).sp, color = Jk.sub)
            }
        }
    }
}

@Composable
fun BatteryBar(fraction: Float, color: Color, height: Dp = 56.dp) {
    val animated by animateFloatAsState(
        targetValue = fraction.coerceIn(0f, 1f),
        animationSpec = tween(durationMillis = 350),
        label = "battery"
    )

    Canvas(modifier = Modifier.fillMaxWidth().height(height)) {
        val nubWidth = 6f
        val bodyWidth = size.width - nubWidth - 4f
        val corner = CornerRadius(8f, 8f)

        drawRoundRect(
            color = Jk.track,
            topLeft = Offset(0f, 0f),
            size = Size(bodyWidth, size.height),
            cornerRadius = corner,
            style = Stroke(width = 2f)
        )
        val nubHeight = size.height * 0.36f
        drawRoundRect(
            color = Jk.track,
            topLeft = Offset(bodyWidth + 2f, (size.height - nubHeight) / 2f),
            size = Size(nubWidth, nubHeight),
            cornerRadius = CornerRadius(2f, 2f)
        )

        val cellWidth = bodyWidth / 100f
        val lit = (animated * 100f).toInt()
        for (i in 0 until 100) {
            val x = i * cellWidth + cellWidth * 0.22f
            drawRect(
                color = if (i < lit) color else Jk.track.copy(alpha = 0.45f),
                topLeft = Offset(x, 6f),
                size = Size(cellWidth * 0.5f, size.height - 12f)
            )
        }
    }
}

@Composable
fun CellBars(cells: List<Double>, minIndex: Int, maxIndex: Int, modifier: Modifier = Modifier) {
    if (cells.isEmpty()) return
    val low = (cells.min() - 0.04)
    val high = (cells.max() + 0.02)
    val span = if (high - low < 0.0001) 0.0001 else (high - low)

    Canvas(modifier = modifier.fillMaxWidth().height(110.dp)) {
        val count = cells.size
        val slot = size.width / count
        val barWidth = slot * 0.62f
        val minHeight = size.height * 0.22f
        for (i in 0 until count) {
            val ratio = ((cells[i] - low) / span).toFloat().coerceIn(0f, 1f)
            val h = minHeight + (size.height - minHeight) * ratio
            val x = i * slot + (slot - barWidth) / 2f
            val index = i + 1
            val color = when {
                index == maxIndex -> Jk.danger
                index == minIndex -> Jk.accentAlt
                else -> Jk.accent.copy(alpha = 0.75f)
            }
            drawRoundRect(
                color = color,
                topLeft = Offset(x, size.height - h),
                size = Size(barWidth, h),
                cornerRadius = CornerRadius(barWidth * 0.35f, barWidth * 0.35f)
            )
        }
    }
}

@Composable
fun MetricCell(title: String, value: String, color: Color = Jk.label) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(Jk.bg.copy(alpha = 0.55f), RoundedCornerShape(10.dp))
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        Text(title, fontSize = 10.sp, color = Jk.sub, maxLines = 1)
        Text(value, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
fun StateChip(title: String, active: Boolean, activeColor: Color = Jk.success) {
    Row(
        modifier = Modifier
            .background(Jk.bg.copy(alpha = 0.55f), RoundedCornerShape(12.dp))
            .padding(horizontal = 10.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        Box(
            modifier = Modifier
                .size(7.dp)
                .background(if (active) activeColor else Jk.track, RoundedCornerShape(4.dp))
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
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 800, easing = LinearEasing),
            repeatMode = RepeatMode.Restart
        ),
        label = "flowPhase"
    )

    Canvas(modifier = modifier) {
        val gap = 16f
        val y = size.height / 2f
        val alpha = if (active) 0.9f else 0.18f
        val offset = phase * gap
        var x = if (reverse) size.width + gap - offset else -gap + offset
        var steps = 0
        while (steps < 80) {
            steps += 1
            if (x > size.width + gap || x < -gap * 2) break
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
            drawPath(path, color = color.copy(alpha = alpha), style = Stroke(width = 2f, cap = StrokeCap.Round))
            x += if (reverse) -gap else gap
        }
    }
}

@Composable
fun PulseDot(color: Color, size: Dp = 20.dp) {
    val transition = rememberInfiniteTransition(label = "pulse")
    val progress by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 1800, easing = LinearEasing),
            repeatMode = RepeatMode.Restart
        ),
        label = "pulseProgress"
    )

    Canvas(modifier = Modifier.size(size)) {
        val base = this.size.minDimension * 0.34f
        val radius = base + (this.size.minDimension * 0.5f - base) * progress
        drawCircle(color = color.copy(alpha = 0.28f * (1f - progress)), radius = radius)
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
    caption: String
) {
    JkCard {
        Text(title, fontSize = 12.sp, color = Jk.sub)
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
            DialGauge(fraction = fraction, valueText = valueText, unit = unit, color = color, size = 118.dp)
        }
        Text(caption, fontSize = 10.sp, color = Jk.sub, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

fun deltaDeviation(cells: List<Double>): Int {
    if (cells.isEmpty()) return 0
    val avg = cells.average()
    return cells.count { abs(it - avg) >= 0.02 }
}
