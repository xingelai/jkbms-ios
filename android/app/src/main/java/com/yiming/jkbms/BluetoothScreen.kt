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
                Box(modifier = Modifier.weight(1f)) { MetricCell("0x01 / 0x02", ble.f01.toString() + " / " + ble.f02.toString()) }
                Box(modifier = Modifier.weight(1f)) { MetricCell("0x03", ble.f03.toString()) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("已发请求", ble.txCount.toString()) }
                Box(modifier = Modifier.weight(1f)) { MetricCell("校验失败", ble.badChecksum.toString(), if (ble.badChecksum > 0) Jk.warning else Jk.label) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("数据命令", ble.cmdText, Jk.accentAlt) }
                Box(modifier = Modifier.weight(1f)) { MetricCell("最后帧类型", ble.lastFrameType) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("特征属性", ble.charProps) }
                Box(modifier = Modifier.weight(1f)) { MetricCell("订阅", ble.subscribeText) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                Box(modifier = Modifier.weight(1f)) { MetricCell("写入", ble.writeText) }
                Box(modifier = Modifier.weight(1f)) { MetricCell("回调次数", ble.callbackCount.toString()) }
            }
            Text("重建 " + ble.rebuildCount + " 次 · 无回包 " + ble.timeoutCount + " 次 · " + ble.passiveText, fontSize = 10.sp, color = Jk.sub)
            Text("帧头 " + ble.lastFrameHead, fontSize = 9.sp, color = Jk.accentAlt)
            Text("首包 " + ble.firstRxHex, fontSize = 9.sp, color = Jk.sub)
            Text("发送 " + ble.lastTxHex, fontSize = 9.sp, color = Jk.sub)
            Text("接收 " + ble.lastRxHex, fontSize = 9.sp, color = if (ble.lastRxHex == "--") Jk.sub else Jk.accentAlt)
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
            Button(
                onClick = { ble.resubscribe() },
                modifier = Modifier.fillMaxWidth(),
                colors = ButtonDefaults.buttonColors(containerColor = Jk.track.copy(alpha = 0.6f), contentColor = Jk.accentAlt),
                shape = RoundedCornerShape(12.dp)
            ) { Text("重新订阅（不重连）", fontSize = 13.sp) }
            Text(
                "订阅成功后先静默监听 3 秒：若设备自己推送电芯帧就不发请求；没有则 0x96 / 0x92 交替轮询并锁定。",
                fontSize = 10.sp,
                color = Jk.sub
            )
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

private fun phaseText(phase: BlePhase): String = when (phase) {
    BlePhase.Idle -> "待机"
    BlePhase.Scanning -> "扫描中"
    BlePhase.Connecting -> "连接中"
    BlePhase.Ready -> "已连通"
    BlePhase.Failed -> "失败"
}

private fun phaseColor(phase: BlePhase): Color = when (phase) {
    BlePhase.Ready -> Jk.success
    BlePhase.Scanning, BlePhase.Connecting -> Jk.warning
    BlePhase.Failed -> Jk.danger
    BlePhase.Idle -> Jk.sub
}
