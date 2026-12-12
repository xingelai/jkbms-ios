package com.yiming.jkbms

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Composable
fun BluetoothScreen(ble: BleManager) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Jk.bg)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text("蓝牙", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Jk.label)

        JkCard(title = "连接状态", trailing = phaseText(ble.phase)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                PulseDot(color = phaseColor(ble.phase), size = 16.dp)
                Text(ble.status, fontSize = 13.sp, color = Jk.label, fontWeight = FontWeight.SemiBold)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("设备", if (ble.deviceName.isEmpty()) "--" else ble.deviceName) }
                Box(modifier = Modifier.weight(1f)) { MetricCell("电芯帧率", Proto.fmt(ble.fps, 1) + " /s", Jk.accentAlt) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("电芯帧", ble.cellFrames.toString()) }
                Box(modifier = Modifier.weight(1f)) { MetricCell("其它帧", ble.otherFrames.toString()) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("已发请求", ble.txCount.toString()) }
                Box(modifier = Modifier.weight(1f)) { MetricCell("无回包", ble.timeoutCount.toString(), if (ble.timeoutCount > 0) Jk.warning else Jk.label) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("数据命令", "0x92 无响应") }
                Box(modifier = Modifier.weight(1f)) { MetricCell("最后帧类型", ble.lastFrameType) }
            }
            Text("请求帧 " + hexOf(Proto.makeCommand(Cmd.CELL, 0)), fontSize = 9.sp, color = Jk.sub)
        }

        JkCard("操作") {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Button(
                    onClick = { if (ble.scanning) ble.stopScan() else ble.startScan() },
                    modifier = Modifier.weight(1f),
                    colors = ButtonDefaults.buttonColors(containerColor = Jk.accent, contentColor = Color.White),
                    shape = RoundedCornerShape(12.dp)
                ) { Text(if (ble.scanning) "停止扫描" else "扫描设备", fontSize = 13.sp) }
                Button(
                    onClick = { ble.disconnect() },
                    modifier = Modifier.weight(1f),
                    colors = ButtonDefaults.buttonColors(containerColor = Jk.track, contentColor = Jk.label),
                    shape = RoundedCornerShape(12.dp)
                ) { Text("断开", fontSize = 13.sp) }
            }
            Text("仅显示名称含 JK 的设备；连接后自动订阅 FFE1 并按轮询间隔发送 0x92。", fontSize = 10.sp, color = Jk.sub)
        }

        JkCard(title = "附近的设备", trailing = ble.devices.size.toString() + " 台") {
            if (ble.devices.isEmpty()) {
                Text("未发现设备，点“扫描设备”开始", fontSize = 12.sp, color = Jk.sub)
            } else {
                for (item in ble.devices) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(Jk.bg.copy(alpha = 0.55f), RoundedCornerShape(10.dp))
                            .clickable { ble.connect(item) }
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Column {
                            Text(item.name, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Jk.label)
                            Text(item.id + "  " + item.rssi + " dBm", fontSize = 9.sp, color = Jk.sub)
                        }
                        Text("连接", fontSize = 12.sp, color = Jk.accent)
                    }
                }
            }
        }
    }
}

private fun hexOf(bytes: ByteArray): String {
    val sb = StringBuilder()
    for (b in bytes) {
        if (sb.isNotEmpty()) sb.append(' ')
        val v = b.toInt() and 0xFF
        if (v < 16) sb.append('0')
        sb.append(Integer.toHexString(v).uppercase())
    }
    return sb.toString()
}

private fun phaseText(phase: BlePhase): String = when (phase) {
    BlePhase.Idle -> "待机"
    BlePhase.Scanning -> "扫描中"
    BlePhase.Connecting -> "连接中"
    BlePhase.Ready -> "已连村"
    BlePhase.Failed -> "失败"
}

private fun phaseColor(phase: BlePhase): Color = when (phase) {
    BlePhase.Ready -> Jk.success
    BlePhase.Scanning, BlePhase.Connecting -> Jk.warning
    BlePhase.Failed -> Jk.danger
    BlePhase.Idle -> Jk.sub
}
