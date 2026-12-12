package com.yiming.jkbms

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.abs

@Composable
fun HomeScreen(ble: BleManager) {
    val info = ble.info
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Jk.bg)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text(
            text = if (ble.deviceName.isEmpty()) "储能监控" else ble.deviceName,
            fontSize = 17.sp,
            fontWeight = FontWeight.SemiBold,
            color = Jk.label
        )

        HeroCard(info)
        FlowCard(info)
        EnergyCard(info)
        GaugeGrid(info)
        CellsCard(info)
        StripRow(info)
        ChipsCard(info)
        TemperatureCard(info)
        SessionCard(ble)
        AlarmCard(info)
    }
}

@Composable
private fun HeroCard(info: CellInfo?) {
    val soc = info?.soc ?: 0
    JkCard {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Column(modifier = Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                DialGauge(
                    fraction = soc / 100f,
                    valueText = if (info == null) "--" else soc.toString(),
                    unit = "%",
                    color = Jk.socColor(soc),
                    size = 150.dp
                )
                Text("剩余电量", fontSize = 11.sp, color = Jk.sub)
            }
            Column(modifier = Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                val cells = info?.enabledCount ?: 0
                val full = if (cells > 0) cells * 3.65 else 14.6
                DialGauge(
                    fraction = if (info == null) 0f else (info.voltage / full).toFloat(),
                    valueText = if (info == null) "--" else Proto.fmt(info.voltage, 2),
                    unit = "V",
                    color = Jk.accent,
                    size = 150.dp
                )
                Text("总电压", fontSize = 11.sp, color = Jk.sub)
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PulseDot(color = stateColor(info))
            Text(chargeText(info), fontSize = 11.sp, color = stateColor(info))
            Box(modifier = Modifier.weight(1f))
            Text(
                text = if (info == null) "-- 串" else info.enabledCount.toString() + " 串 · 均值 " + Proto.fmt(info.avgV, 3) + " V",
                fontSize = 11.sp,
                color = Jk.sub
            )
        }
    }
}

@Composable
private fun FlowCard(info: CellInfo?) {
    val charging = info?.charging == true
    val discharging = info?.discharging == true
    JkCard(title = "能量流", trailing = flowCaption(info)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Column(
                modifier = Modifier.size(width = 54.dp, height = 46.dp),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Text(
                    text = if (charging) "输入" else "储能",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = if (charging) Jk.success else Jk.accentAlt
                )
                Text("板端", fontSize = 9.sp, color = Jk.sub)
            }
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                FlowStripes(
                    active = charging || discharging,
                    reverse = discharging,
                    color = stateColor(info),
                    modifier = Modifier.fillMaxWidth().height(16.dp)
                )
                Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        text = if (info == null) "--" else Proto.fmt(abs(info.power), 0),
                        fontSize = 24.sp,
                        fontWeight = FontWeight.Bold,
                        color = stateColor(info)
                    )
                    Text("W", fontSize = 11.sp, color = Jk.sub)
                }
            }
            Column(
                modifier = Modifier.size(width = 54.dp, height = 46.dp),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Text((info?.soc ?: 0).toString() + "%", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Jk.accentAlt)
                Text("电池", fontSize = 9.sp, color = Jk.sub)
            }
        }
    }
}

private fun flowCaption(info: CellInfo?): String {
    if (info == null) return "--"
    return when {
        info.charging -> "充入 " + Proto.fmt(info.current, 2) + " A"
        info.discharging -> "放出 " + Proto.fmt(abs(info.current), 2) + " A"
        else -> "静置"
    }
}

@Composable
private fun EnergyCard(info: CellInfo?) {
    val soc = info?.soc ?: 0
    JkCard(
        title = "剩余能量",
        trailing = if (info == null) "--" else "总 " + Proto.fmt(info.fullKwh, 2) + " kWh"
    ) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text(
                text = if (info == null) "--" else Proto.fmt(info.remainingKwh, 2),
                fontSize = 32.sp,
                fontWeight = FontWeight.Bold,
                color = Jk.accentAlt
            )
            Text("  kWh", fontSize = 12.sp, color = Jk.sub)
            Box(modifier = Modifier.weight(1f))
            Text(
                text = if (info == null) "-- %" else soc.toString() + " %",
                fontSize = 20.sp,
                fontWeight = FontWeight.Bold,
                color = Jk.socColor(soc)
            )
        }
        BatteryBar(fraction = soc / 100f, color = Jk.socColor(soc))
        Row(modifier = Modifier.fillMaxWidth()) {
            MiniStat("剩余容量", if (info == null) "--" else Proto.fmt(info.remainingAh, 1) + " Ah", Modifier.weight(1f))
            MiniStat("总容量", if (info == null) "--" else Proto.fmt(info.fullAh, 1) + " Ah", Modifier.weight(1f))
            MiniStat("满电能量", if (info == null) "--" else Proto.fmt(info.fullKwh, 2) + " kWh", Modifier.weight(1f))
            MiniStat("剩余能量", if (info == null) "--" else Proto.fmt(info.remainingKwh, 2) + " kWh", Modifier.weight(1f))
        }
    }
}

@Composable
private fun MiniStat(title: String, value: String, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier,
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        Text(title, fontSize = 9.sp, color = Jk.sub, maxLines = 1)
        Text(value, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Jk.label, maxLines = 1)
    }
}

@Composable
private fun GaugeGrid(info: CellInfo?) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(modifier = Modifier.weight(1f)) {
                DialTile(
                    title = "功率",
                    valueText = if (info == null) "--" else Proto.fmt(abs(info.power), 0),
                    unit = "W",
                    fraction = if (info == null) 0f else (abs(info.power) / 5000.0).toFloat(),
                    color = stateColor(info),
                    caption = chargeText(info)
                )
            }
            Box(modifier = Modifier.weight(1f)) {
                DialTile(
                    title = "电流",
                    valueText = if (info == null) "--" else Proto.fmt(abs(info.current), 2),
                    unit = "A",
                    fraction = if (info == null) 0f else (abs(info.current) / 100.0).toFloat(),
                    color = Jk.accentAlt,
                    caption = if (info?.discharging == true) "放出电流" else "充入电流"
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
                    caption = if (info == null) "--" else "压差 " + Proto.fmt(info.delta * 1000, 0) + " mV"
                )
            }
            Box(modifier = Modifier.weight(1f)) {
                DialTile(
                    title = "最高温度",
                    valueText = if (info == null) "--" else Proto.tempText(info.hottest),
                    unit = "℃",
                    fraction = if (info == null) 0f else ((info.hottest + 10) / 80.0).toFloat().coerceIn(0f, 1f),
                    color = Jk.tempColor(info?.hottest ?: 25.0),
                    caption = if (info == null) "--" else "均 " + Proto.tempText(info.tempAverage) + " ℃"
                )
            }
        }
    }
}

@Composable
private fun CellsCard(info: CellInfo?) {
    JkCard(
        title = "单串电压",
        trailing = if (info == null) "--" else "压差 " + Proto.fmt(info.delta * 1000, 0) + " mV · 偏离 " + deltaDeviation(info.cells) + " 只"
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
private fun StripRow(info: CellInfo?) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(Jk.card, RoundedCornerShape(16.dp))
            .padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        MiniStat("剩余容量", if (info == null) "--" else Proto.fmt(info.remainingAh, 1) + " Ah", Modifier.weight(1f))
        MiniStat("满充", if (info == null) "--" else Proto.fmt(info.fullAh, 1) + " Ah", Modifier.weight(1f))
        MiniStat("循环", if (info == null) "--" else info.cycles.toString() + " 次", Modifier.weight(1f))
        MiniStat("SOH", if (info == null) "--" else info.soh.toString() + "%", Modifier.weight(1f))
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
private fun TemperatureCard(info: CellInfo?) {
    JkCard("温度", trailing = if (info == null) "--" else "最高 " + Proto.tempText(info.hottest) + " ℃") {
        val temps = listOf(
            "MOS" to (info?.mosTemp ?: -99.0),
            "T1" to (info?.t1 ?: -99.0),
            "T2" to (info?.t2 ?: -99.0),
            "T3" to (info?.t3 ?: -99.0),
            "T4" to (info?.t4 ?: -99.0),
            "T5" to (info?.t5 ?: -99.0)
        )
        for (rowStart in listOf(0, 3)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                for (i in rowStart until rowStart + 3) {
                    val item = temps[i]
                    Column(modifier = Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(item.first, fontSize = 9.sp, color = Jk.sub)
                        DialGauge(
                            fraction = ((item.second + 10) / 80.0).toFloat().coerceIn(0f, 1f),
                            valueText = Proto.tempText(item.second),
                            unit = "",
                            color = Jk.tempColor(item.second),
                            size = 74.dp,
                            showTicks = false
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SessionCard(ble: BleManager) {
    JkCard("链路诊断", trailing = ble.status) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            Box(modifier = Modifier.weight(1f)) { MetricCell("电芯帧", ble.cellFrames.toString()) }
            Box(modifier = Modifier.weight(1f)) { MetricCell("其它帧", ble.otherFrames.toString()) }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            Box(modifier = Modifier.weight(1f)) { MetricCell("已发请求", ble.txCount.toString()) }
            Box(modifier = Modifier.weight(1f)) { MetricCell("电芯帧率", Proto.fmt(ble.fps, 1) + " /s") }
        }
    }
}

@Composable
private fun AlarmCard(info: CellInfo?) {
    JkCard("告警") {
        if (info == null) {
            Text("暂无数据", fontSize = 12.sp, color = Jk.sub)
        } else if (info.alarmMask == 0L) {
            Text("无告警", fontSize = 12.sp, color = Jk.success)
        } else {
            Text("告警位 0x" + java.lang.Long.toHexString(info.alarmMask), fontSize = 12.sp, color = Jk.danger)
        }
    }
}

private fun stateColor(info: CellInfo?): Color {
    if (info == null) return Jk.sub
    return when {
        info.charging -> Jk.success
        info.discharging -> Jk.warning
        else -> Jk.accent
    }
}

private fun chargeText(info: CellInfo?): String {
    if (info == null) return "未连接"
    return when {
        info.charging -> "充电中 · 输入"
        info.discharging -> "放电中 · 输出"
        else -> "静置"
    }
}
