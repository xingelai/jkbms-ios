package com.yiming.jkbms

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bluetooth
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Speed
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat

class MainActivity : ComponentActivity() {

    private lateinit var ble: BleManager

    private val permissionLauncher =
        registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ble = BleManager(applicationContext)
        requestPermissions()
        setContent { AppRoot(ble) }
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
fun AppRoot(ble: BleManager) {
    var tab by remember { mutableStateOf(0) }
    val scheme = darkColorScheme(
        primary = Jk.accent,
        secondary = Jk.accentAlt,
        background = Jk.bg,
        surface = Jk.card,
        onPrimary = Color.White,
        onBackground = Jk.label,
        onSurface = Jk.label
    )

    MaterialTheme(colorScheme = scheme) {
        Scaffold(
            containerColor = Jk.bg,
            bottomBar = {
                NavigationBar(containerColor = Jk.card, tonalElevation = 0.dp) {
                    TabItem(Icons.Filled.Speed, "信息", tab == 0) { tab = 0 }
                    TabItem(Icons.Filled.Bluetooth, "蓝牙", tab == 1) { tab = 1 }
                    TabItem(Icons.Filled.Settings, "设置", tab == 2) { tab = 2 }
                }
            }
        ) { innerPadding ->
            Box(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
                when (tab) {
                    0 -> HomeScreen(ble)
                    1 -> BluetoothScreen(ble)
                    else -> SettingsScreen(ble)
                }
            }
        }
    }
}

@Composable
private fun RowScope.TabItem(
    icon: ImageVector,
    label: String,
    selected: Boolean,
    onClick: () -> Unit
) {
    NavigationBarItem(
        selected = selected,
        onClick = onClick,
        icon = { Icon(imageVector = icon, contentDescription = label) },
        label = { Text(label, fontSize = 10.sp) },
        colors = NavigationBarItemDefaults.colors(
            selectedIconColor = Jk.accentAlt,
            selectedTextColor = Jk.accentAlt,
            unselectedIconColor = Jk.sub,
            unselectedTextColor = Jk.sub,
            indicatorColor = Jk.bg
        )
    )
}
