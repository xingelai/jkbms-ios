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
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Composable
fun SettingsScreen(ble: BleManager) {
    var rate by remember { mutableStateOf(400L) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Jk.bg)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text("设置", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Jk.label)

        JkCard("采集频率") {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                RateButton("250 ms", rate == 250L, Modifier.weight(1f)) { rate = 250L; ble.setPollInterval(250L) }
                RateButton("400 ms", rate == 400L, Modifier.weight(1f)) { rate = 400L; ble.setPollInterval(400L) }
                RateButton("1000 ms", rate == 1000L, Modifier.weight(1f)) { rate = 1000L; ble.setPollInterval(1000L) }
            }
            Text(
                "默认 400 ms；如果帧率还是低，先试 250 ms，信道拥挤则回 1000 ms。",
                fontSize = 10.sp,
                color = Jk.sub
            )
        }

        JkCard("当前版本") {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text("极空储能 Android", fontSize = 13.sp, color = Jk.label)
                Text("2.0.3", fontSize = 13.sp, color = Jk.accentAlt, fontWeight = FontWeight.SemiBold)
            }
            Text("协议：FFE0 / FFE1 · 300 字节帧 · sum8 校验", fontSize = 10.sp, color = Jk.sub)
            Text("命令：0x96 / 0x92 电芯，0x97 设备信息", fontSize = 10.sp, color = Jk.sub)
        }

        JkCard("说明") {
            Text(
                "本 App 只读监控，不下发任何写入型指令；电芯帧字段偏移按 JK-BMS 通用协议解析。" +
                    "若一直显示 -- 或帧率长期 0.0，请到“蓝牙”页看 0x02 计数是否在增长。",
                fontSize = 10.sp,
                color = Jk.sub
            )
        }
    }
}

@Composable
private fun RateButton(
    label: String,
    selected: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Box(
        modifier = modifier
            .background(if (selected) Jk.accent else Jk.bg.copy(alpha = 0.55f), RoundedCornerShape(12.dp))
            .clickable { onClick() }
            .padding(vertical = 10.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = label,
            fontSize = 12.sp,
            color = if (selected) Color.White else Jk.sub,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal
        )
    }
}
