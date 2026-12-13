package com.yiming.jkbms

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.abs

private val metrics = listOf(
    Triple("功率", "W", 0),
    Triple("电流", "A", 1),
    Triple("总电压", "V", 2),
    Triple("SOC", "%", 3),
    Triple("最高温", "℃", 4),
    Triple("压差", "mV", 5)
)

@Composable
fun ChartsScreen(ble: BleManager) {
    var metric by remember { mutableStateOf(0) }
    var span by remember { mutableStateOf(0) }
    val samples = History.samples

    val now = System.currentTimeMillis()
    val windowMs = when (span) {
        0 -> 60_000L
        1 -> 300_000L
        else -> 1_200_000L
    }
    val filtered = samples.filter { now - it.t <= windowMs }
    val values = filtered.map { sampleValue(it, metric) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Jk.backdrop)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 14.dp)
            .padding(top = 10.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text("曲线", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Jk.label)

        JkCard {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
                for ((i, m) in metrics.withIndex()) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(12.dp))
                            .background(if (metric == i) Jk.accent.copy(alpha = 0.2f) else Jk.bg.copy(alpha = 0.5f))
                            .clickable { metric = i }
                            .padding(vertical = 8.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            m.first,
                            fontSize = 10.sp,
                            color = if (metric == i) Jk.accent else Jk.sub,
                            fontWeight = if (metric == i) FontWeight.SemiBold else FontWeight.Normal
                        )
                    }
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                SpanChip("近 1 分钟", span == 0) { span = 0 }
                SpanChip("近 5 分钟", span == 1) { span = 1 }
                SpanChip("20 分钟", span == 2) { span = 2 }
            }

            ChartCanvas(values = values, color = metricColor(metric), unit = metrics[metric].second)

            val maxV = if (values.isEmpty()) 0f else values.max()
            val minV = if (values.isEmpty()) 0f else values.min()
            val avgV = if (values.isEmpty()) 0f else values.average().toFloat()
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                MiniMetric("最大", Proto.fmt(maxV.toDouble(), digitsFor(metric)))
                MiniMetric("平均", Proto.fmt(avgV.toDouble(), digitsFor(metric)))
                MiniMetric("最小", Proto.fmt(minV.toDouble(), digitsFor(metric)))
                MiniMetric("样本", values.size.toString())
            }
            Text(
                "数据只保存在本机内存，最多 20 分钟；退出 App 会清空。",
                fontSize = 10.sp,
                color = Jk.sub
            )
        }

        JkCard("即时快照") {
            val info = ble.info
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("功率", if (info == null) "--" else Proto.fmt(abs(info.power), 0) + " W") }
                Box(modifier = Modifier.weight(1f)) { MetricCell("电流", if (info == null) "--" else Proto.fmt(info.current, 2) + " A") }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("电压", if (info == null) "--" else Proto.fmt(info.voltage, 2) + " V") }
                Box(modifier = Modifier.weight(1f)) { MetricCell("压差", if (info == null) "--" else Proto.fmt(info.delta * 1000, 0) + " mV") }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("SOC", if (info == null) "--" else info.soc.toString() + " %") }
                Box(modifier = Modifier.weight(1f)) { MetricCell("最高温", if (info == null) "--" else Proto.tempText(info.hottest) + " ℃") }
            }
        }

        JkCard("建议") {
            val info = ble.info
            when {
                info == null -> Text("连上保护板后开始记录。", fontSize = 11.sp, color = Jk.sub)
                info.delta >= 0.05 -> Text("压差已超 50 mV，建议做一次均衡或检查单串连接。", fontSize = 11.sp, color = Jk.danger)
                info.hottest >= 40 -> Text("最高温已超 40 ℃，注意通风。", fontSize = 11.sp, color = Jk.warning)
                else -> Text("当前运行平稳，压差与温度都在正常区间。", fontSize = 11.sp, color = Jk.success)
            }
        }
    }
}

@Composable
private fun SpanChip(label: String, selected: Boolean, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) Jk.track else Jk.bg.copy(alpha = 0.5f))
            .clickable { onClick() }
            .padding(horizontal = 12.dp, vertical = 7.dp)
    ) {
        Text(label, fontSize = 10.sp, color = if (selected) Jk.label else Jk.sub)
    }
}

@Composable
private fun MiniMetric(label: String, value: String) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(label, fontSize = 9.sp, color = Jk.sub)
        Text(value, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Jk.label)
    }
}

@Composable
private fun ChartCanvas(values: List<Float>, color: Color, unit: String) {
    Box(modifier = Modifier.fillMaxWidth().height(190.dp)) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val gridColor = Color(0x14FFFFFF)
            for (i in 0..4) {
                val y = size.height * i / 4f
                drawLine(gridColor, Offset(0f, y), Offset(size.width, y), strokeWidth = 1f)
            }
            if (values.size < 2) return@Canvas
            val minV = values.min()
            val maxV = values.max()
            val pad = if (maxV - minV < 0.5f) 1f else (maxV - minV) * 0.15f
            val low = minV - pad
            val high = maxV + pad
            val span = high - low
            val stepX = size.width / (values.size - 1)

            fun yOf(v: Float): Float = size.height - ((v - low) / span) * size.height * 0.92f - size.height * 0.04f

            val line = Path()
            values.forEachIndexed { i, v ->
                val x = i * stepX
                val y = yOf(v)
                if (i == 0) line.moveTo(x, y) else line.lineTo(x, y)
            }
            val area = Path().apply {
                addPath(line)
                lineTo(size.width, size.height)
                lineTo(0f, size.height)
                close()
            }
            drawPath(
                path = area,
                brush = Brush.verticalGradient(listOf(color.copy(alpha = 0.35f), Color.Transparent))
            )
            drawPath(path = line, color = color, style = Stroke(width = 2.6f, cap = StrokeCap.Round))
            drawCircle(color = color, radius = 4f, center = Offset(size.width, yOf(values.last())))
        }
        Text(unit, fontSize = 9.sp, color = Jk.sub, modifier = Modifier.align(Alignment.TopEnd))
    }
}

private fun sampleValue(s: Sample, metric: Int): Float = when (metric) {
    0 -> abs(s.power).toFloat()
    1 -> abs(s.current).toFloat()
    2 -> s.voltage.toFloat()
    3 -> s.soc.toFloat()
    4 -> s.temp.toFloat()
    else -> (s.delta * 1000).toFloat()
}

private fun metricColor(metric: Int): Color = when (metric) {
    0 -> Jk.success
    1 -> Jk.gold
    2 -> Jk.accent
    3 -> Jk.accentAlt
    4 -> Jk.danger
    else -> Jk.violet
}

private fun digitsFor(metric: Int): Int = when (metric) {
    2 -> 2
    3 -> 0
    else -> 1
}
