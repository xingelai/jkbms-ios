package com.yiming.jkbms

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.abs

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(ble: BleManager) {
    val info = ble.info
    var sheetKey by remember { mutableStateOf<String?>(null) }
    var wantConnect by remember { mutableStateOf(false) }
    val tap = rememberTap()

    LaunchedEffect(ble.devices.size) {
        if (wantConnect && ble.devices.isNotEmpty()) {
            wantConnect = false
            ble.connect(ble.devices.first())
        }
    }

    Box(modifier = Modifier.fillMaxSize().background(Jk.backdrop)) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 14.dp)
                .padding(top = 10.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            HeaderRow(ble, onConnect = {
                tap()
                if (ble.phase == BlePhase.Ready) ble.disconnect() else { wantConnect = true; ble.startScan() }
            })

            Revealed(0) { HeroCard(info) { tap(); sheetKey = "hero" } }
            Revealed(1) { FlowCard(info) }
            Revealed(2) { EnergyCard(info) { tap(); sheetKey = "energy" } }
            Revealed(3) { GaugeGrid(info) { key -> tap(); sheetKey = key } }
            Revealed(4) { CellsCard(info) { tap(); sheetKey = "cells" } }
            Revealed(5) { TemperatureCard(info) { tap(); sheetKey = "temps" } }
            Revealed(6) { ChipsCard(info) }
            Revealed(7) { SessionCard(ble) { tap(); sheetKey = "session" } }
            Revealed(8) { AlarmCard(info) }
        }
    }

    if (sheetKey != null) {
        val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ModalBottomSheet(
            onDismissRequest = { sheetKey = null },
            sheetState = state,
            containerColor = Jk.card,
            contentColor = Jk.label
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 20.dp)
                    .padding(bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Text(sheetTitle(sheetKey!!), fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Jk.label)
                SheetBody(sheetKey!!, info, ble)
            }
        }
    }
}

private fun sheetTitle(key: String): String = when (key) {
    "hero" -> "电量与电压详情"
    "energy" -> "能量与容量"
    "power" -> "功率详情"
    "current" -> "电流详情"
    "delta" -> "压差详情"
    "temp" -> "温度详情"
    "cells" -> "全部电芯"
    "temps" -> "全部温度探头"
    "session" -> "链路与会话"
    else -> "详情"
}

@Composable
private fun SheetBody(key: String, info: CellInfo?, ble: BleManager) {
    when (key) {
        "cells" -> {
            if (info == null || info.cells.isEmpty()) {
                Text("暂无电芯数据", color = Jk.sub, fontSize = 12.sp)
            } else {
                info.cells.forEachIndexed { i, v ->
                    val idx = i + 1
                    val color = when (idx) {
                        info.maxIndex -> Jk.danger
                        info.minIndex -> Jk.accentAlt
                        else -> Jk.label
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp),
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text("第 " + idx + " 串", fontSize = 13.sp, color = Jk.sub)
                        Text(Proto.fmt(v, 3) + " V", fontSize = 13.sp, color = color, fontWeight = FontWeight.SemiBold)
                    }
                    DashedDivider()
                }
                Text("压差 " + Proto.fmt(info.delta * 1000, 0) + " mV · 偏离均值 " + deltaDeviation(info.cells) + " 只", fontSize = 11.sp, color = Jk.sub)
            }
        }
        "temps" -> {
            if (info == null) {
                Text("暂无数据", color = Jk.sub, fontSize = 12.sp)
            } else {
                val list = listOf(
                    "MOS 管" to info.mosTemp,
                    "探头 1" to info.t1,
                    "探头 2" to info.t2,
                    "探头 3" to info.t3,
                    "探头 4" to info.t4,
                    "探头 5" to info.t5
                )
                list.forEach { pair ->
                    Row(modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text(pair.first, fontSize = 13.sp, color = Jk.sub)
                        Text(Proto.tempText(pair.second) + " ℃", fontSize = 13.sp, color = Jk.tempColor(pair.second), fontWeight = FontWeight.SemiBold)
                    }
                    DashedDivider()
                }
            }
        }
        "session" -> {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("电芯帧", ble.cellFrames.toString()) }
                Box(modifier = Modifier.weight(1f)) { MetricCell("其它帧", ble.otherFrames.toString()) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("帧率", Proto.fmt(ble.fps, 1) + " /s") }
                Box(modifier = Modifier.weight(1f)) { MetricCell("已发请求", ble.txCount.toString()) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("数据命令", ble.cmdText) }
                Box(modifier = Modifier.weight(1f)) { MetricCell("重建", ble.rebuildCount.toString()) }
            }
            Text("状态：" + ble.status, fontSize = 11.sp, color = Jk.sub)
        }
        else -> {
            if (info == null) {
                Text("暂无数据", color = Jk.sub, fontSize = 12.sp)
            } else {
                DetailRow("总电压", Proto.fmt(info.voltage, 3) + " V")
                DetailRow("单体均值", Proto.fmt(info.avgV, 3) + " V")
                DetailRow("最大 / 最小", Proto.fmt(info.maxV, 3) + " V / " + Proto.fmt(info.minV, 3) + " V")
                DetailRow("压差", Proto.fmt(info.delta * 1000, 0) + " mV")
                DetailRow("电流", Proto.fmt(info.current, 2) + " A")
                DetailRow("功率", Proto.fmt(info.power, 0) + " W")
                DetailRow("剩余容量", Proto.fmt(info.remainingAh, 1) + " Ah")
                DetailRow("满充容量", Proto.fmt(info.fullAh, 1) + " Ah")
                DetailRow("剩余能量", Proto.fmt(info.remainingKwh, 2) + " kWh")
                DetailRow("满电能量", Proto.fmt(info.fullKwh, 2) + " kWh")
                DetailRow("循环次数", info.cycles.toString() + " 次")
                DetailRow("SOH", info.soh.toString() + " %")
                DetailRow("串数", info.enabledCount.toString() + " 串")
            }
        }
    }
}

@Composable
private fun DetailRow(name: String, value: String) {
    Row(modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(name, fontSize = 13.sp, color = Jk.sub)
        Text(value, fontSize = 13.sp, color = Jk.label, fontWeight = FontWeight.SemiBold)
    }
    DashedDivider()
}

@Composable
private fun HeaderRow(ble: BleManager, onConnect: () -> Unit) {
    val connected = ble.phase == BlePhase.Ready
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(
                text = if (ble.deviceName.isEmpty()) "储能监控" else ble.deviceName,
                fontSize = 20.sp,
                fontWeight = FontWeight.Bold,
                color = Jk.label
            )
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                PulseDot(color = if (connected) Jk.success else Jk.sub, size = 12.dp)
                Text(
                    text = if (connected) "实时刷新 " + Proto.fmt(ble.fps, 1) + " 帧/秒" else "未连接",
                    fontSize = 11.sp,
                    color = Jk.sub
                )
            }
        }
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(16.dp))
                .background(if (connected) Jk.success.copy(alpha = 0.14f) else Jk.accent.copy(alpha = 0.16f))
                .clickable { onConnect() }
                .padding(horizontal = 14.dp, vertical = 9.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(if (connected) "断开" else "连接", fontSize = 12.sp, color = if (connected) Jk.success else Jk.accent, fontWeight = FontWeight.Medium)
        }
    }
}

@Composable
private fun HeroCard(info: CellInfo?, onClick: () -> Unit) {
    val soc = info?.soc ?: 0
    JkCard(onClick = onClick, accent = Jk.accent) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            DialGauge(
                fraction = soc / 100f,
                valueText = if (info == null) "--" else soc.toString(),
                unit = "%",
                color = Jk.socColor(soc),
                size = 148.dp
            )
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                KeyValue("总电压", if (info == null) "--" else Proto.fmt(info.voltage, 2), "V", Jk.label)
                KeyValue("电流", if (info == null) "--" else Proto.fmt(abs(info.current), 2), "A", if (info?.charging == true) Jk.success else Jk.gold)
                KeyValue("功率", if (info == null) "--" else Proto.fmt(abs(info.power), 0), "W", stateColor(info))
            }
        }
        DashedDivider()
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Text(chargeText(info), fontSize = 11.sp, color = stateColor(info))
            Text(if (info == null) "--" else info.enabledCount.toString() + " 串 · 均 " + Proto.fmt(info.avgV, 3) + " V", fontSize = 11.sp, color = Jk.sub)
        }
    }
}

@Composable
private fun KeyValue(title: String, value: String, unit: String, color: Color) {
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(title, fontSize = 10.sp, color = Jk.sub)
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(value, fontSize = 19.sp, fontWeight = FontWeight.SemiBold, color = color)
            Text(unit, fontSize = 10.sp, color = Jk.sub, modifier = Modifier.padding(bottom = 3.dp))
        }
    }
}

@Composable
private fun FlowCard(info: CellInfo?) {
    val charging = info?.charging == true
    val discharging = info?.discharging == true
    val soc = info?.soc ?: 0
    val amps = abs(info?.current ?: 0.0)
    val watts = abs(info?.power ?: 0.0)
    val intensity = (amps / 120.0).toFloat().coerceIn(0f, 1f)

    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        EnergyFlowCard(
            title = "充电回路",
            route = "MPPT → 电池",
            batteryText = soc.toString() + "%",
            batteryColor = Jk.socColor(soc),
            nodeLabel = "MPPT",
            nodeSub = "光伏输入",
            reverse = true,
            active = charging,
            color = Jk.success,
            amps = if (charging) amps else 0.0,
            watts = if (charging) watts else 0.0,
            intensity = if (charging) intensity else 0f
        )
        EnergyFlowCard(
            title = "放电回路",
            route = "电池 → 逆变器",
            batteryText = soc.toString() + "%",
            batteryColor = Jk.socColor(soc),
            nodeLabel = "逆变器",
            nodeSub = "负载输出",
            reverse = false,
            active = discharging,
            color = Jk.gold,
            amps = if (discharging) amps else 0.0,
            watts = if (discharging) watts else 0.0,
            intensity = if (discharging) intensity else 0f
        )
        Text(
            "两栏共用电池端电流传感器，同一时刻只有一路在流通。",
            fontSize = 9.sp,
            color = Jk.sub
        )
    }
}

@Composable
private fun EnergyFlowCard(
    title: String,
    route: String,
    batteryText: String,
    batteryColor: Color,
    nodeLabel: String,
    nodeSub: String,
    reverse: Boolean,
    active: Boolean,
    color: Color,
    amps: Double,
    watts: Double,
    intensity: Float
) {
    val ink = if (active) color else Jk.sub
    JkCard(title = title, trailing = if (active) route else "待机", accent = ink) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Column(
                modifier = Modifier.width(54.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                Text(batteryText, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = batteryColor)
                Text("电池", fontSize = 9.sp, color = Jk.sub)
            }
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                EnergyStream(
                    active = active,
                    reverse = reverse,
                    color = ink,
                    intensity = intensity,
                    modifier = Modifier.fillMaxWidth().height(14.dp)
                )
                Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(
                        text = if (active) Proto.fmt(amps, 2) else "—",
                        fontSize = 21.sp,
                        fontWeight = FontWeight.Bold,
                        color = ink
                    )
                    if (active) {
                        Text("A", fontSize = 10.sp, color = Jk.sub, modifier = Modifier.padding(bottom = 3.dp))
                    }
                    Spacer(modifier = Modifier.weight(1f))
                    Text(
                        text = if (active) Proto.fmt(watts, 0) + " W" else "",
                        fontSize = 10.sp,
                        color = Jk.sub
                    )
                }
            }
            Column(
                modifier = Modifier.width(54.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                Text(nodeLabel, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = if (active) Jk.label else Jk.sub)
                Text(nodeSub, fontSize = 9.sp, color = Jk.sub)
            }
        }
    }
}

@Composable
private fun EnergyStream(
    active: Boolean,
    reverse: Boolean,
    color: Color,
    intensity: Float,
    modifier: Modifier = Modifier
) {
    val k = intensity.coerceIn(0f, 1f)
    val transition = rememberInfiniteTransition(label = "stream")
    val phase by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(1200, easing = LinearEasing), RepeatMode.Restart),
        label = "streamPhase"
    )

    Canvas(modifier = modifier) {
        val gap = 17f
        val y = size.height / 2f
        val alpha = if (!active) 0.14f else 0.40f + 0.60f * k
        val travel = if (active) gap * (0.5f + 4.5f * k) else 0f
        val offset = phase * travel
        val arm = 3.6f + 2.0f * k
        val strokeWidth = 1.6f + 1.4f * k

        var x = if (reverse) size.width + gap - offset else -gap + offset
        var steps = 0
        while (steps < 120) {
            steps += 1
            if (x > size.width + gap || x < -gap * 2f) break
            val t = (x / size.width).coerceIn(0f, 1f)
            val fade = 0.30f + 0.70f * t
            val arrow = Path()
            if (reverse) {
                arrow.moveTo(x, y - arm)
                arrow.lineTo(x - arm, y)
                arrow.lineTo(x, y + arm)
            } else {
                arrow.moveTo(x, y - arm)
                arrow.lineTo(x + arm, y)
                arrow.lineTo(x, y + arm)
            }
            drawPath(
                path = arrow,
                color = color.copy(alpha = (alpha * fade).coerceIn(0f, 1f)),
                style = Stroke(width = strokeWidth, cap = StrokeCap.Round)
            )
            x += if (reverse) -gap else gap
        }
    }
}

@Composable
private fun EnergyCard(info: CellInfo?, onClick: () -> Unit) {
    val soc = info?.soc ?: 0
    JkCard(title = "剩余能量", trailing = if (info == null) "--" else "总 " + Proto.fmt(info.fullKwh, 2) + " kWh", onClick = onClick) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text(
                text = if (info == null) "--" else Proto.fmt(info.remainingKwh, 2),
                fontSize = 34.sp,
                fontWeight = FontWeight.Bold,
                color = Jk.accentAlt
            )
            Text("  kWh", fontSize = 12.sp, color = Jk.sub)
            Spacer(modifier = Modifier.weight(1f))
            Text(
                text = if (info == null) "--" else Proto.fmt(info.remainingAh, 0) + " Ah",
                fontSize = 12.sp,
                color = Jk.sub
            )
        }
        BatteryBar(fraction = soc / 100f, color = Jk.socColor(soc))
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            MiniStat("SOC", if (info == null) "--" else soc.toString() + "%", Jk.socColor(soc))
            MiniStat("循环", if (info == null) "--" else info.cycles.toString() + " 次")
            MiniStat("SOH", if (info == null) "--" else info.soh.toString() + "%", Jk.sohColor(info?.soh ?: 0))
        }
    }
}

@Composable
private fun MiniStat(title: String, value: String, color: Color = Jk.label) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(title, fontSize = 9.sp, color = Jk.sub)
        Text(value, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = color)
    }
}

@Composable
private fun GaugeGrid(info: CellInfo?, onOpen: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(modifier = Modifier.weight(1f)) {
                DialTile(
                    title = "功率",
                    valueText = if (info == null) "--" else Proto.fmt(abs(info.power), 0),
                    unit = "W",
                    fraction = if (info == null) 0f else (abs(info.power) / 5000.0).toFloat(),
                    color = stateColor(info),
                    caption = chargeText(info),
                    onClick = { onOpen("power") }
                )
            }
            Box(modifier = Modifier.weight(1f)) {
                DialTile(
                    title = "电流",
                    valueText = if (info == null) "--" else Proto.fmt(abs(info.current), 2),
                    unit = "A",
                    fraction = if (info == null) 0f else (abs(info.current) / 100.0).toFloat(),
                    color = Jk.accentAlt,
                    caption = if (info?.discharging == true) "放出电流" else "充入电流",
                    onClick = { onOpen("current") }
                )
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(modifier = Modifier.weight(1f)) {
                DialTile(
                    title = "实时压差",
                    valueText = if (info == null) "--" else Proto.fmt(info.delta * 1000, 0),
                    unit = "mV",
                    fraction = if (info == null) 0f else (info.delta / 0.1).toFloat(),
                    color = Jk.deltaColor(info?.delta ?: 0.0),
                    caption = if (info == null) "--" else "最高 − 最低",
                    onClick = { onOpen("delta") }
                )
            }
            Box(modifier = Modifier.weight(1f)) {
                DialTile(
                    title = "最高温度",
                    valueText = if (info == null) "--" else Proto.tempText(info.hottest),
                    unit = "℃",
                    fraction = if (info == null) 0f else ((info.hottest + 10) / 80.0).toFloat().coerceIn(0f, 1f),
                    color = Jk.tempColor(info?.hottest ?: 25.0),
                    caption = if (info == null) "--" else "均 " + Proto.tempText(info.tempAverage) + " ℃",
                    onClick = { onOpen("temp") }
                )
            }
        }
    }
}

@Composable
private fun CellsCard(info: CellInfo?, onClick: () -> Unit) {
    JkCard(
        title = "单串电压",
        trailing = if (info == null) "--" else "压差 " + Proto.fmt(info.delta * 1000, 0) + " mV",
        onClick = onClick
    ) {
        if (info == null || info.cells.isEmpty()) {
            Text("暂无电芯数据", fontSize = 12.sp, color = Jk.sub)
        } else {
            CellBars(cells = info.cells, minIndex = info.minIndex, maxIndex = info.maxIndex)
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text("最低 #" + info.minIndex + "  " + Proto.fmt(info.minV, 3) + " V", fontSize = 11.sp, color = Jk.accentAlt)
                Text("最高 #" + info.maxIndex + "  " + Proto.fmt(info.maxV, 3) + " V", fontSize = 11.sp, color = Jk.danger)
            }
        }
    }
}

@Composable
private fun TemperatureCard(info: CellInfo?, onClick: () -> Unit) {
    val temps = listOf(
        "MOS" to (info?.mosTemp ?: -99.0),
        "T1" to (info?.t1 ?: -99.0),
        "T2" to (info?.t2 ?: -99.0),
        "T3" to (info?.t3 ?: -99.0),
        "T4" to (info?.t4 ?: -99.0),
        "T5" to (info?.t5 ?: -99.0)
    )
    JkCard("温度", trailing = if (info == null) "--" else "最高 " + Proto.tempText(info.hottest) + " ℃", onClick = onClick) {
        for (rowStart in listOf(0, 3)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
                for (i in rowStart until rowStart + 3) {
                    val item = temps[i]
                    Column(modifier = Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                        DialGauge(
                            fraction = ((item.second + 10) / 80.0).toFloat().coerceIn(0f, 1f),
                            valueText = Proto.tempText(item.second),
                            unit = "",
                            color = Jk.tempColor(item.second),
                            size = 76.dp,
                            showTicks = false
                        )
                        Text(item.first, fontSize = 9.sp, color = Jk.sub)
                    }
                }
            }
        }
    }
}

@Composable
private fun ChipsCard(info: CellInfo?) {
    JkCard("开关状态") {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
            StateChip("充电", info?.charging == true)
            StateChip("放电", info?.discharging == true)
            StateChip("均衡", info?.balancing == true, activeColor = Jk.accent)
            StateChip("加热", info?.heating == true, activeColor = Jk.danger)
        }
    }
}

@Composable
private fun SessionCard(ble: BleManager, onClick: () -> Unit) {
    JkCard("链路诊断", trailing = ble.status, onClick = onClick) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            Box(modifier = Modifier.weight(1f)) { MetricCell("电芯帧", ble.cellFrames.toString()) }
            Box(modifier = Modifier.weight(1f)) { MetricCell("帧率", Proto.fmt(ble.fps, 1) + " /s", Jk.accentAlt) }
        }
    }
}

@Composable
private fun AlarmCard(info: CellInfo?) {
    JkCard("告警") {
        if (info == null) {
            Text("暂无数据", fontSize = 12.sp, color = Jk.sub)
        } else if (info.alarmMask == 0L) {
            Text("无告警 · 运行正常", fontSize = 12.sp, color = Jk.success)
        } else {
            Text("告警位 0x" + java.lang.Long.toHexString(info.alarmMask), fontSize = 12.sp, color = Jk.danger)
        }
    }
}

private fun stateColor(info: CellInfo?): Color {
    if (info == null) return Jk.sub
    return when {
        info.charging -> Jk.success
        info.discharging -> Jk.gold
        else -> Jk.accent
    }
}

private fun chargeText(info: CellInfo?): String {
    if (info == null) return "未连接"
    return when {
        info.charging -> "充电中 · 能量输入"
        info.discharging -> "放电中 · 能量输出"
        else -> "静置待机"
    }
}
