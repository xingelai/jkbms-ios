package com.yiming.jkbms

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import java.util.UUID

enum class BlePhase { Idle, Scanning, Connecting, Ready, Failed }

data class DeviceItem(val id: String, val name: String, val rssi: Int)

class BleManager(private val context: Context) {

    var phase by mutableStateOf(BlePhase.Idle)
    var status by mutableStateOf("未连接")
    var devices by mutableStateOf<List<DeviceItem>>(emptyList())
    var scanning by mutableStateOf(false)
    var deviceName by mutableStateOf("")
    var info by mutableStateOf<CellInfo?>(null)
    var cellFrames by mutableStateOf(0)
    var otherFrames by mutableStateOf(0)
    var txCount by mutableStateOf(0)
    var timeoutCount by mutableStateOf(0)
    var fps by mutableStateOf(0.0)
    var lastFrameType by mutableStateOf("--")

    private val handler = Handler(Looper.getMainLooper())
    private var counter = 0
    private var buffer = ByteArray(0)
    private var gatt: BluetoothGatt? = null
    private var writeChar: BluetoothGattCharacteristic? = null
    private var lastSendAt = 0L
    private var lastFrameAt = 0L
    private var lastCellAt = 0L
    private val frameTimes = ArrayList<Long>()
    private var pollInterval = 500L

    private val manager: BluetoothManager
        get() = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager

    private val adapter get() = manager.adapter
    private val scanner get() = adapter.bluetoothLeScanner

    private val scanCallback = object : ScanCallback() {
        @SuppressLint("MissingPermission")
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            val name = result.device.name ?: return
            if (!name.uppercase().contains("JK")) return
            val item = DeviceItem(result.device.address, name, result.rssi)
            val list = devices.toMutableList()
            val index = list.indexOfFirst { it.id == item.id }
            if (index >= 0) list[index] = item else list.add(item)
            devices = list
        }

        override fun onScanFailed(errorCode: Int) {
            status = "扫描失败：" + errorCode
            scanning = false
        }
    }

    fun startScan() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !hasPermission()) {
            status = "缺少蓝牙权限"
            return
        }
        if (!adapter.isEnabled) {
            status = "请先打开手机蓝牙"
            return
        }
        devices = emptyList()
        scanning = true
        phase = BlePhase.Scanning
        status = "正在扫描 JK 设备…"
        val settings = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build()
        try {
            scanner.startScan(null, settings, scanCallback)
        } catch (e: Exception) {
            status = "扫描启动失败：" + e.message
            scanning = false
        }
    }

    @SuppressLint("MissingPermission")
    fun stopScan() {
        scanning = false
        try { scanner.stopScan(scanCallback) } catch (e: Exception) { }
        if (phase == BlePhase.Scanning) {
            phase = BlePhase.Idle
            status = "已停止扫描"
        }
    }

    @SuppressLint("MissingPermission")
    fun connect(item: DeviceItem) {
        stopScan()
        val device = adapter.getRemoteDevice(item.id)
        deviceName = item.name
        phase = BlePhase.Connecting
        status = "正在连接 " + item.name + "…"
        gatt = device.connectGatt(context, false, gattCallback, 2)
    }

    @SuppressLint("MissingPermission")
    fun disconnect() {
        stopPolling()
        try {
            gatt?.disconnect()
            gatt?.close()
        } catch (e: Exception) { }
        gatt = null
        writeChar = null
        info = null
        phase = BlePhase.Idle
        status = "已断开"
    }

    private val gattCallback = object : BluetoothGattCallback() {
        @SuppressLint("MissingPermission")
        override fun onConnectionStateChange(g: BluetoothGatt, statusCode: Int, newState: Int) {
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                phase = BlePhase.Connecting
                status = "已连接，正在发现服务…"
                g.discoverServices()
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                stopPolling()
                phase = BlePhase.Idle
                status = "连接已断开"
                info = null
                writeChar = null
            }
        }

        override fun onServicesDiscovered(g: BluetoothGatt, statusCode: Int) {
            val service = g.getService(UUID.fromString(Proto.SERVICE))
            val chars = service?.characteristics
            val target = chars?.firstOrNull { it.uuid == UUID.fromString(Proto.CHAR) } ?: chars?.firstOrNull()
            if (target == null) {
                phase = BlePhase.Failed
                status = "未找到通信特征"
                return
            }
            writeChar = target
            g.setCharacteristicNotification(target, true)
            val descriptor = target.getDescriptor(Proto.CCCD)
            if (descriptor != null) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    g.writeDescriptor(descriptor, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
                } else {
                    descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                    g.writeDescriptor(descriptor)
                }
            } else {
                beginStream()
            }
        }

        override fun onDescriptorWrite(g: BluetoothGatt, descriptor: BluetoothGattDescriptor, statusCode: Int) {
            beginStream()
        }

        override fun onCharacteristicChanged(
            g: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            value: ByteArray
        ) {
            ingest(value)
        }

        @Deprecated("Deprecated in Java")
        override fun onCharacteristicChanged(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            val value = characteristic.value ?: return
            ingest(value)
        }
    }

    private fun beginStream() {
        phase = BlePhase.Ready
        status = "已连通 · 数据正常"
        buffer = ByteArray(0)
        lastCellAt = System.currentTimeMillis()
        startPolling()
    }

    private fun startPolling() {
        stopPolling()
        handler.postDelayed(pollRunnable, 100)
    }

    private fun stopPolling() {
        handler.removeCallbacks(pollRunnable)
    }

    private val pollRunnable = object : Runnable {
        override fun run() {
            sendCellRequest()
            refreshRate()
            handler.postDelayed(this, pollInterval)
        }
    }

    @SuppressLint("MissingPermission")
    private fun sendCellRequest() {
        val g = gatt ?: return
        val c = writeChar ?: return
        counter = (counter + 1) and 0xFF
        val payload = Proto.makeCommand(Cmd.CELL, counter)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                g.writeCharacteristic(c, payload, BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE)
            } else {
                c.writeType = BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
                c.value = payload
                g.writeCharacteristic(c)
            }
            txCount += 1
            lastSendAt = System.currentTimeMillis()
        } catch (e: Exception) {
            status = "写入失败：" + e.message
        }
    }

    private fun refreshRate() {
        val now = System.currentTimeMillis()
        frameTimes.removeAll { now - it > 3000 }
        fps = frameTimes.size / 3.0
        if (lastSendAt > 0 && now - lastSendAt > 1500 && lastFrameAt < lastSendAt) {
            timeoutCount += 1
            lastSendAt = now
        }
    }

    private fun ingest(bytes: ByteArray) {
        buffer += bytes
        if (buffer.size > Proto.FRAME * 8) {
            buffer = buffer.copyOfRange(buffer.size - Proto.FRAME * 8, buffer.size)
        }
        var rounds = 0
        while (rounds < 16) {
            rounds += 1
            val offset = headerOffset()
            if (offset < 0) {
                if (buffer.size > 3) buffer = buffer.copyOfRange(buffer.size - 3, buffer.size)
                return
            }
            if (offset > 0) buffer = buffer.copyOfRange(offset, buffer.size)
            if (buffer.size < Proto.FRAME) return
            val frame = buffer.copyOfRange(0, Proto.FRAME)
            if ((frame[Proto.FRAME - 1].toInt() and 0xFF) == Proto.checksum(frame, Proto.FRAME - 1)) {
                buffer = buffer.copyOfRange(Proto.FRAME, buffer.size)
                handleFrame(frame)
            } else {
                buffer = buffer.copyOfRange(1, buffer.size)
            }
        }
    }

    private fun headerOffset(): Int {
        var i = 0
        while (i + 4 <= buffer.size) {
            if ((buffer[i].toInt() and 0xFF) == 0x55 &&
                (buffer[i + 1].toInt() and 0xFF) == 0xAA &&
                (buffer[i + 2].toInt() and 0xFF) == 0xEB &&
                (buffer[i + 3].toInt() and 0xFF) == 0x90
            ) return i
            i += 1
        }
        return -1
    }

    private fun handleFrame(frame: ByteArray) {
        val now = System.currentTimeMillis()
        lastFrameAt = now
        val type = frame[4].toInt() and 0xFF
        lastFrameType = String.format("0x%02X", type)
        if (type == 0x02) {
            val parsed = Proto.parseCellInfo(frame)
            if (parsed == null) {
                otherFrames += 1
                return
            }
            cellFrames += 1
            lastCellAt = now
            frameTimes.add(now)
            info = parsed
            phase = BlePhase.Ready
        } else {
            otherFrames += 1
            if (type == 0x03) {
                val name = readString(frame, 46, 16)
                if (name.isNotEmpty()) deviceName = name
            }
        }
    }

    private fun readString(frame: ByteArray, offset: Int, length: Int): String {
        val sb = StringBuilder()
        for (i in 0 until length) {
            val b = frame[offset + i].toInt() and 0xFF
            if (b == 0) break
            sb.append(b.toChar())
        }
        return sb.toString()
    }

    fun setPollInterval(millis: Long) {
        pollInterval = millis
    }

    private fun hasPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED &&
                ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
        } else {
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        }
    }

    fun release() {
        stopPolling()
        try { disconnect() } catch (e: Exception) { }
    }
}
