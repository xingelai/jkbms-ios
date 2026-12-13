package com.yiming.jkbms

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bluetooth
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.ShowChart
import androidx.compose.material.icons.filled.Speed
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat

class MainActivity : ComponentActivity() {

    private lateinit var ble: BleManager

    private val permissionLauncher =
        registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        AppPrefs.load(applicationContext)
        ble = BleManager(applicationContext)
        ble.setPollInterval(AppPrefs.pollMs)
        requestPermissions()
        setContent { AppRoot(ble, this) }
    }

    private fun requestPermissions() {
        val wanted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        val missing = wanted.filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isNotEmpty()) permissionLauncher.launch(missing.toTypedArray())
    }

    override fun onDestroy() {
        super.onDestroy()
        if (this::ble.isInitialized) ble.release()
    }
}

@Composable
fun AppRoot(ble: BleManager, activity: Activity) {
    var tab by remember { mutableStateOf(0) }
    val view = LocalView.current
    val systemDark = isSystemInDarkTheme()
    val mode = AppPrefs.themeMode
    val dark = when (mode) {
        ThemeMode.System -> systemDark
        ThemeMode.Light -> false
        ThemeMode.Dark -> true
    }
    // 在进入子树组合前把当前明暗写进色板；切换时由 key(dark) 触发整体重绘
    Jk.dark = dark

    val scheme = if (dark) {
        darkColorScheme(
            primary = Jk.accent,
            secondary = Jk.accentAlt,
            background = Jk.bg,
            surface = Jk.card,
            onPrimary = Color.White,
            onBackground = Jk.label,
            onSurface = Jk.label
        )
    } else {
        lightColorScheme(
            primary = Jk.accent,
            secondary = Jk.accentAlt,
            background = Jk.bg,
            surface = Jk.card,
            onPrimary = Color.White,
            onBackground = Jk.label,
            onSurface = Jk.label
        )
    }

    SideEffect {
        val window = activity.window
        window.statusBarColor = Jk.bg.toArgb()
        window.navigationBarColor = Jk.bg.toArgb()
        WindowCompat.getInsetsController(window, view).apply {
            isAppearanceLightStatusBars = !dark
            isAppearanceLightNavigationBars = !dark
        }
    }

    LaunchedEffect(ble.info) {
        val i = ble.info
        if (i != null) {
            History.push(
                Sample(
                    t = System.currentTimeMillis(),
                    power = i.power,
                    current = i.current,
                    voltage = i.voltage,
                    soc = i.soc,
                    temp = i.hottest,
                    delta = i.delta
                )
            )
        }
    }

    MaterialTheme(colorScheme = scheme) {
        key(dark) {
            Scaffold(
                containerColor = Jk.bg,
                bottomBar = { GlassBottomBar(tab) { tab = it } }
            ) { innerPadding ->
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(innerPadding)
                ) {
                    AnimatedContent(
                        targetState = tab,
                        transitionSpec = {
                            val forward = targetState > initialState
                            (
                                slideInHorizontally(tween(260)) { w -> if (forward) w / 6 else -w / 6 } + fadeIn(tween(220))
                                ).togetherWith(
                                slideOutHorizontally(tween(220)) { w -> if (forward) -w / 10 else w / 10 } + fadeOut(tween(160))
                            )
                        },
                        label = "tabContent",
                        modifier = Modifier.fillMaxSize()
                    ) { index ->
                        when (index) {
                            0 -> HomeScreen(ble)
                            1 -> ChartsScreen(ble)
                            2 -> BluetoothScreen(ble)
                            else -> SettingsScreen(ble)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun GlassBottomBar(tab: Int, onSelect: (Int) -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(Jk.bg)
            .navigationBarsPadding()
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(1.dp)
                .background(Jk.hairline)
        )
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(58.dp)
                .background(Jk.card.copy(alpha = 0.96f)),
            verticalAlignment = Alignment.CenterVertically
        ) {
            TabButton(Icons.Filled.Speed, "信息", tab == 0) { onSelect(0) }
            TabButton(Icons.Filled.ShowChart, "曲线", tab == 1) { onSelect(1) }
            TabButton(Icons.Filled.Bluetooth, "蓝牙", tab == 2) { onSelect(2) }
            TabButton(Icons.Filled.Settings, "设置", tab == 3) { onSelect(3) }
        }
    }
}

@Composable
private fun RowScope.TabButton(
    icon: ImageVector,
    label: String,
    selected: Boolean,
    onClick: () -> Unit
) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.9f else 1f,
        animationSpec = spring(dampingRatio = 0.6f, stiffness = Spring.StiffnessMediumLow),
        label = "tabScale"
    )

    Column(
        modifier = Modifier
            .weight(1f)
            .height(58.dp)
            .clickable(interactionSource = interaction, indication = null) {
                haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                onClick()
            }
            .scale(scale),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Box(contentAlignment = Alignment.Center) {
            if (selected) {
                Box(
                    modifier = Modifier
                        .size(32.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(Jk.accent.copy(alpha = 0.16f))
                )
            }
            Icon(
                imageVector = icon,
                contentDescription = label,
                tint = if (selected) Jk.accent else Jk.sub,
                modifier = Modifier.size(21.dp)
            )
        }
        Text(
            text = label,
            fontSize = 10.sp,
            color = if (selected) Jk.accent else Jk.sub,
            modifier = Modifier.padding(top = 3.dp)
        )
    }
}
