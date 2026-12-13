package com.yiming.jkbms

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Composable
fun SettingsScreen(ble: BleManager) {
    var copied by remember { mutableStateOf(false) }
    var cleared by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val tap = rememberTap()
    val versionName = remember {
        runCatching {
            context.packageManager.getPackageInfo(context.packageName, 0).versionName
        }.getOrNull() ?: "2.3.1"
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Jk.backdrop)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 14.dp)
            .padding(top = 10.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text("设置", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Jk.label)

        JkCard("外观", accent = Jk.violet) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(Jk.bg.copy(alpha = 0.6f))
                    .border(1.dp, Jk.hairline, RoundedCornerShape(14.dp))
                    .padding(3.dp),
                horizontalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                ThemeMode.values().forEach { mode ->
                    Segment(
                        label = mode.label,
                        selected = AppPrefs.themeMode == mode,
                        modifier = Modifier.weight(1f)
                    ) {
                        tap()
                        AppPrefs.setTheme(context, mode)
                    }
                }
            }
            Text(AppPrefs.themeMode.desc, fontSize = 10.sp, color = Jk.sub)
        }

        JkCard("采集频率", accent = Jk.accent) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                AppPrefs.POLL_CHOICES.forEach { ms ->
                    RateButton(
                        label = ms.toString() + " ms",
                        selected = AppPrefs.pollMs == ms,
                        modifier = Modifier.weight(1f)
                    ) {
                        tap()
                        AppPrefs.setPoll(context, ms)
                        ble.setPollInterval(ms)
                    }
                }
            }
            Text(
                "默认 1000 ms：请求最省、信道最宽松，长时间挂机也稳。" +
                    "想要更跟手可切 400 ms，250 ms 只适合短时抢帧。",
                fontSize = 10.sp,
                color = Jk.sub
            )
        }

        JkCard("数据", accent = Jk.violet) {
            ActionRow("复制诊断信息", if (copied) "已复制" else "点按复制") {
                tap()
                copyToClipboard(context, diagnostics(ble, versionName))
                copied = true
            }
            DashedDivider()
            ActionRow("清空历史曲线", if (cleared) "已清空" else "") {
                tap()
                History.clear()
                cleared = true
            }
            Text("曲线最多保留 20 分钟，仅存在内存里。", fontSize = 10.sp, color = Jk.sub)
        }

        JkCard("当前版本") {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text("极空储能 Android", fontSize = 13.sp, color = Jk.label)
                Text(versionName, fontSize = 13.sp, color = Jk.accentAlt, fontWeight = FontWeight.SemiBold)
            }
            Text("协议：FFE0 / FFE1 · 300 字节帧 · sum8 校验", fontSize = 10.sp, color = Jk.sub)
            Text("命令：0x96 / 0x92 电芯，0x97 设备信息", fontSize = 10.sp, color = Jk.sub)
        }

        JkCard("说明") {
            Text(
                "本 App 只读监控，不下发写入型指令；电芯帧字段偏移按 JK-BMS 通用协议解析。" +
                    "若一直显示 -- 或帧率长期 0.0，请到“蓝牙”页看 0x02 计数是否在增长。",
                fontSize = 10.sp,
                color = Jk.sub
            )
        }
    }
}

private fun diagnostics(ble: BleManager, versionName: String): String {
    val sb = StringBuilder()
    sb.appendLine("JK-BMS Android " + versionName + " 诊断")
    sb.appendLine("theme=" + AppPrefs.themeMode.name + " poll=" + AppPrefs.pollMs + "ms")
    sb.appendLine("device=" + ble.deviceName)
    sb.appendLine("phase=" + ble.phase + " status=" + ble.status)
    sb.appendLine("cmd=" + ble.cmdText)
    sb.appendLine("cellFrames=" + ble.cellFrames + " otherFrames=" + ble.otherFrames + " tx=" + ble.txCount)
    sb.appendLine("fps=" + Proto.fmt(ble.fps, 2) + " badChecksum=" + ble.badChecksum + " rebuild=" + ble.rebuildCount)
    sb.appendLine("charProps=" + ble.charProps + " sub=" + ble.subscribeText + " write=" + ble.writeText)
    sb.appendLine("firstRx=" + ble.firstRxHex)
    sb.appendLine("lastFrameHead=" + ble.lastFrameHead)
    sb.appendLine("f01=" + ble.f01 + " f02=" + ble.f02 + " f03=" + ble.f03)
    sb.appendLine("passive=" + ble.passiveText)
    sb.appendLine("lastRx=" + ble.lastRxHex)
    sb.appendLine("lastTx=" + ble.lastTxHex)
    return sb.toString()
}

private fun copyToClipboard(context: Context, text: String) {
    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    cm.setPrimaryClip(ClipData.newPlainText("JK-BMS diagnostics", text))
}

@Composable
private fun ActionRow(title: String, hint: String, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() }
            .padding(vertical = 6.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, fontSize = 13.sp, color = Jk.label)
        Text(hint, fontSize = 11.sp, color = Jk.accentAlt)
    }
}

@Composable
private fun Segment(
    label: String,
    selected: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    val shape = RoundedCornerShape(11.dp)
    val bg by animateColorAsState(
        targetValue = if (selected) Jk.accent else Color.Transparent,
        animationSpec = tween(180),
        label = "segBg"
    )
    val fg by animateColorAsState(
        targetValue = if (selected) Color.White else Jk.sub,
        animationSpec = tween(180),
        label = "segFg"
    )
    Box(
        modifier = modifier
            .clip(shape)
            .background(bg)
            .clickable { onClick() }
            .padding(vertical = 9.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = label,
            fontSize = 12.sp,
            color = fg,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal
        )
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
