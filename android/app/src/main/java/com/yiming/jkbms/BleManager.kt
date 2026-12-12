package com.yiming.jkbms

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothDevice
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
    var lastRxHex by mutableStateOf("--")
    var lastTxHex by mutableStateOf("--")
    var subscribeText by mutableStateOf("--")
    var writeText by mutableStateOf("--")
    var charProps by mutableStateOf("--")
    var rebuildCount by mutableStateOf(0)
    var callbackCount by mutableStateOf(0)

    private val handler = Handler(Looper.getMainLooper())
    private var counter = 0
    private var buffer = ByteArray(0)
    private var gatt: BluetoothGatt? = null
    private var writeChar: BluetoothGattCharacteristic? = null
    private var lastSendAt = 0L
    private var lastFrameAt = 0L
    private var lastCellAt = 0L
    private var streamStartAt = 0L
    private val frameTimes = ArrayList<Long>()
    private var pollInterval = 500L

    private var preferNoResponse = true
    private var indicateMode = false
    private var subscribed = false
    private var handshakes = 0

    private val manager: BluetoothManager =
        context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager

    private val adapter get() = manager.adapter
    private val scanner get() = adapter.bluetoothLeScanner

    private val scanCallback = object : ScanCallback() {
        @SuppressLint("MissingPermission")
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            val name = result.device.name ?: return
            if (!name.contains("JK", ignoreCase = true)) return
            val item = DeviceItem(result.device.address, name, result.rssi)
            val list = devices.toMutableList()
            val index = list.indexOfFirst { it.id == item.id }
            if (index >= 0) list[index] = item else list.add(item)
            devices = list
        }

        override fun onScanFailed(errorCode: Int) {
            scanning = false
            phase = BlePhase.Failed
            status = "扫描失败：" + errorCode
        }
    }

    @SuppressLint("MissingPermission")
    fun startScan() {
        if (!hasPermission()) {
            status = "缺少蓝牙权限"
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
            scanning = false
            status = "扫描异常：" + e.message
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
        try {
            gatt?.disconnect()
            gatt?.close()
        } catch (e: Exception) { }
        gatt = null
        writeChar = null
        subscribed = false
        handshakes = 0
        rebuildCount = 0
        cellFrames = 0
        otherFrames = 0
        txCount = 0
        timeoutCount = 0
        callbackCount = 0
        fps = 0.0
        info = null
        buffer = ByteArray(0)
        frameTimes.clear()
        lastFrameAt = 0L
        streamStartAt = System.currentTimeMillis()
        lastFrameType = "--"
        lastRxHex = "--"
        lastTxHex = "--"
        subscribeText = "--"
        writeText = "--"
        charProps = "--"
        preferNoResponse = true
        indicateMode = false

        val device = adapter.getRemoteDevice(item.id)
        deviceName = item.name
        phase = BlePhase.Connecting
        status = "正在连接 " + item.name + "…"
        gatt = device.connectGatt(context, false, gattCallback, BluetoothDevice.TRANSPORT_LE)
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
        subscribed = false
        info = null
        phase = BlePhase.Idle
        status = "已断开"
    }

    private val gattCallback = object : BluetoothGattCallback() {
        @SuppressLint("MissingPermission")
        override fun onConnectionStateChange(g: BluetoothGatt, statusCode: Int, newState: Int) {
            if (newState == BluetoothProfile.STATE_CONNECTED && statusCode == BluetoothGatt.GATT_SUCCESS) {
                phase = BlePhase.Connecting
                status = "已连接，正在协商 MTU…"
                try { g.requestConnectionPriority(BluetoothGatt.CONNECTION_PRIORITY_HIGH) } catch (e: Exception) { }
                try { g.requestMtu(185) } catch (e: Exception) { }
                g.discoverServices()
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                stopPolling()
                subscribed = false
                phase = BlePhase.Idle
                status = "连接已断开（status=" + statusCode + "）"
                info = null
                writeChar = null
            }
        }

        override fun onMtuChanged(g: BluetoothGatt, mtu: Int, statusCode: Int) {
            status = "已连接，MTU " + mtu + "，正在订阅…"
        }

        @SuppressLint("MissingPermission")
        override fun onServicesDiscovered(g: BluetoothGatt, statusCode: Int) {
            if (statusCode != BluetoothGatt.GATT_SUCCESS) {
                phase = BlePhase.Failed
                status = "服务发现失败：" + statusCode
                return
            }
            val service = g.getService(UUID.fromString(Proto.SERVICE))
            val chars = service?.characteristics
            val target = chars?.firstOrNull { it.uuid == UUID.fromString(Proto.CHAR) }
                ?: chars?.firstOrNull()
            if (target == null) {
                phase = BlePhase.Failed
                status = "未找到通信特征"
                return
            }
            writeChar = target
            charProps = propertyText(target)
            if ((target.properties and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) == 0) {
                preferNoResponse = false
            }
            if ((target.properties and BluetoothGattCharacteristic.PROPERTY_NOTIFY) == 0 &&
                (target.properties and BluetoothGattCharacteristic.PROPERTY_INDICATE) != 0
            ) {
                indicateMode = true
            }
            startNotify(g, target)
        }

        override fun onDescriptorWrite(g: BluetoothGatt, descriptor: BluetoothGattDescriptor, statusCode: Int) {
            if (statusCode == BluetoothGatt.GATT_SUCCESS) {
                subscribeText = if (indicateMode) "Indicate 已开启" else "Notify 已开启"
                if (!subscribed) {
                    subscribed = true
                    beginStream()
                }
            } else {
                subscribeText = "CCCD 写入失败 " + statusCode
                val c = writeChar
                if (!indicateMode && c != null) {
                    indicateMode = true
                    writeCccd(g, c)
                } else {
                    phase = BlePhase.Failed
                    status = "订阅失败，请断开重连"
                }
            }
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

    @SuppressLint("MissingPermission")
    private fun startNotify(g: BluetoothGatt, c: BluetoothGattCharacteristic) {
        val ok = try { g.setCharacteristicNotification(c, true) } catch (e: Exception) { false }
        subscribeText = if (ok) "正在订阅…" else "本地订阅注册失败"
        writeCccd(g, c)
    }

    @SuppressLint("MissingPermission")
    private fun writeCccd(g: BluetoothGatt, c: BluetoothGattCharacteristic) {
        val descriptor = c.getDescriptor(Proto.CCCD)
        if (descriptor == null) {
            subscribeText = "无 CCCD，直接收包"
            if (!subscribed) {
                subscribed = true
                beginStream()
            }
            return
        }
        val value = if (indicateMode) {
            BluetoothGattDescriptor.ENABLE_INDICATION_VALUE
        } else {
            BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                g.writeDescriptor(descriptor, value)
            } else {
                @Suppress("DEPRECATION")
                descriptor.value = value
                @Suppress("DEPRECATION")
                g.writeDescriptor(descriptor)
            }
        } catch (e: Exception) {
            subscribeText = "CCCD 异常：" + e.message
        }
    }

    private fun beginStream() {
        phase = BlePhase.Ready
        status = "已连通 · 等待数据"
        buffer = ByteArray(0)
        streamStartAt = System.currentTimeMillis()
        lastCellAt = streamStartAt
        sendDeviceInfo()
        startPolling()
    }

    private fun startPolling() {
        stopPolling()
        handler.postDelayed(pollRunnable, 120)
    }

    private fun stopPolling() {
        handler.removeCallbacks(pollRunnable)
    }

    private val pollRunnable = object : Runnable {
        override fun run() {
            sendCellRequest()
            refreshRate()
            checkStall(System.currentTimeMillis())
            handler.postDelayed(this, pollInterval)
        }
    }

    private fun sendDeviceInfo() {
        val g = gatt ?: return
        val c = writeChar ?: return
        val payload = Proto.makeCommand(Cmd.DEVICE, counter)
        counter = (counter + 1) and 0xFF
        if (writeBytes(payload)) {
            lastTxHex = hexOf(payload)
            txCount += 1
            lastSendAt = System.currentTimeMillis()
        }
    }

    private fun sendCellRequest() {
        val payload = Proto.makeCommand(Cmd.CELL, counter)
        counter = (counter + 1) and 0xFF
        if (!writeBytes(payload)) return
        lastTxHex = hexOf(payload)
        txCount += 1
        lastSendAt = System.currentTimeMillis()
    }

    @SuppressLint("MissingPermission")
    private fun writeBytes(payload: ByteArray): Boolean {
        val g = gatt ?: return false
        val c = writeChar ?: return false
        var ok = attemptWrite(g, c, payload)
        if (!ok && preferNoResponse) {
            preferNoResponse = false
            ok = attemptWrite(g, c, payload)
        }
        writeText = if (ok) {
            if (preferNoResponse) "无响应写入 · ok" else "有响应写入 · ok"
        } else {
            "写入被拒"
        }
        return ok
    }

    @SuppressLint("MissingPermission")
    private fun attemptWrite(g: BluetoothGatt, c: BluetoothGattCharacteristic, payload: ByteArray): Boolean {
        val type = if (preferNoResponse) {
            BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
        } else {
            BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
        }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                g.writeCharacteristic(c, payload, type) == BluetoothGatt.GATT_SUCCESS
            } else {
                @Suppress("DEPRECATION")
                c.writeType = type
                @Suppress("DEPRECATION")
                c.value = payload
                @Suppress("DEPRECATION")
                g.writeCharacteristic(c)
            }
        } catch (e: Exception) {
            false
        }
    }

    private fun refreshRate() {
        val now = System.currentTimeMillis()
        frameTimes.removeAll { now - it > 3000 }
        fps = frameTimes.size / 3.0
    }

    private fun checkStall(now: Long) {
        if (!subscribed) return
        val g = gatt ?: return
        val c = writeChar ?: return
        val anchor = if (lastFrameAt > 0) lastFrameAt else streamStartAt
        if (now - anchor < 3500) return
        if (handshakes >= 4) {
            if (phase != BlePhase.Failed) {
                phase = BlePhase.Failed
                status = "设备始终未回包，请断开后重连"
                timeoutCount += 1
            }
            return
        }
        handshakes += 1
        rebuildCount = handshakes
        timeoutCount += 1
        buffer = ByteArray(0)
        streamStartAt = now
        if (handshakes % 2 == 0) preferNoResponse = !preferNoResponse
        if (handshakes >= 3) indicateMode = !indicateMode
        status = "无回包，重新握手 #" + handshakes
        try { g.setCharacteristicNotification(c, true) } catch (e: Exception) { }
        writeCccd(g, c)
        sendDeviceInfo()
    }

    private fun ingest(bytes: ByteArray) {
        callbackCount += 1
        if (bytes.isEmpty()) return
        lastRxHex = hexOf(bytes)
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
        handshakes = 0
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
            status = "已连通 · 数据正常"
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

    private fun propertyText(c: BluetoothGattCharacteristic): String {
        val p = c.properties
        val sb = StringBuilder()
        if (p and BluetoothGattCharacteristic.PROPERTY_WRITE != 0) sb.append("W ")
        if (p and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE != 0) sb.append("WNR ")
        if (p and BluetoothGattCharacteristic.PROPERTY_NOTIFY != 0) sb.append("N ")
        if (p and BluetoothGattCharacteristic.PROPERTY_INDICATE != 0) sb.append("I")
        return if (sb.isEmpty()) "--" else sb.toString().trim()
    }

    private fun hexOf(bytes: ByteArray): String {
        val sb = StringBuilder()
        var i = 0
        while (i < bytes.size && i < 24) {
            if (i > 0) sb.append(' ')
            val v = bytes[i].toInt() and 0xFF
            if (v < 16) sb.append('0')
            sb.append(Integer.toHexString(v).uppercase())
            i += 1
        }
        if (bytes.size > 24) sb.append(" …(" + bytes.size + "B)")
        return sb.toString()
    }

    fun resubscribe() {
        val g = gatt ?: return
        val c = writeChar ?: return
        handshakes = 0
        timeoutCount = 0
        rebuildCount = 0
        subscribed = false
        preferNoResponse = true
        indicateMode = false
        buffer = ByteArray(0)
        streamStartAt = System.currentTimeMillis()
        status = "重新订阅中…"
        try { g.setCharacteristicNotification(c, true) } catch (e: Exception) { }
        writeCccd(g, c)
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
