package com.yiming.jkbms

import java.util.Locale

enum class Cmd(val value: Int) {
    CELL(0x92),
    CELL_ALT(0x96),
    DEVICE(0x97)
}

object Proto {
    const val FRAME = 300
    const val SERVICE = "0000ffe0-0000-1000-8000-00805f9b34fb"
    const val CHAR = "0000ffe1-0000-1000-8000-00805f9b34fb"
    val CCCD = java.util.UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")

    fun makeCommand(cmd: Cmd, counter: Int): ByteArray {
        val f = ByteArray(20)
        f[0] = 0xAA.toByte()
        f[1] = 0x55.toByte()
        f[2] = 0x90.toByte()
        f[3] = 0xEB.toByte()
        f[4] = cmd.value.toByte()
        f[5] = 0
        f[16] = counter.toByte()
        var sum = 0
        for (i in 0 until 19) sum += f[i].toInt() and 0xFF
        f[19] = (sum and 0xFF).toByte()
        return f
    }

    fun u16(b: ByteArray, i: Int): Int =
        (b[i].toInt() and 0xFF) or ((b[i + 1].toInt() and 0xFF) shl 8)

    fun i16(b: ByteArray, i: Int): Int {
        val v = u16(b, i)
        return if (v > 32767) v - 65536 else v
    }

    fun u32(b: ByteArray, i: Int): Long =
        (u16(b, i).toLong() and 0xFFFFL) or ((u16(b, i + 2).toLong() and 0xFFFFL) shl 16)

    fun i32(b: ByteArray, i: Int): Int = u32(b, i).toInt()

    fun checksum(b: ByteArray, len: Int): Int {
        var s = 0
        for (i in 0 until len) s += b[i].toInt() and 0xFF
        return s and 0xFF
    }

    fun parseCellInfo(f: ByteArray): CellInfo? {
        if (f.size < FRAME) return null
        if ((f[4].toInt() and 0xFF) != 0x02) return null

        val mask = u32(f, 70)
        val cells = ArrayList<Double>()
        for (i in 0 until 32) {
            if ((mask shr i) and 1L == 0L) continue
            cells.add(u16(f, 6 + i * 2) / 1000.0)
        }

        val minIdx = (f[79].toInt() and 0xFF) + 1
        val maxIdx = (f[78].toInt() and 0xFF) + 1
        val minV = u16(f, 6 + (minIdx - 1) * 2) / 1000.0
        val maxV = u16(f, 6 + (maxIdx - 1) * 2) / 1000.0
        val current = i32(f, 158) / 1000.0
        val voltage = u32(f, 150) / 1000.0

        val temps = DoubleArray(6)
        temps[0] = i16(f, 144) / 10.0
        temps[1] = i16(f, 162) / 10.0
        temps[2] = i16(f, 164) / 10.0
        temps[3] = i16(f, 258) / 10.0
        temps[4] = i16(f, 256) / 10.0
        temps[5] = i16(f, 254) / 10.0

        // 198/199 只是“充电/放电 MOS 允许”，两块 MOS 通常都开着，不能用它判断当前在充还是在放，
        // 真正的方向看电流符号。已与极空官方 App 对拍确认：负电流 = 放电，正电流 = 充电。
        // 0.5 A 死区用来过滤静置时的采样噪声。
        val chargeMosOn = (f[198].toInt() and 0xFF) == 1
        val dischargeMosOn = (f[199].toInt() and 0xFF) == 1
        val chargingNow = chargeMosOn && current > 0.5
        val dischargingNow = dischargeMosOn && current < -0.5

        return CellInfo(
            voltage = voltage,
            current = current,
            soc = f[173].toInt() and 0xFF,
            remainingAh = u32(f, 174) / 1000.0,
            fullAh = u32(f, 178) / 1000.0,
            cycles = i32(f, 182),
            soh = (f[190].toInt() and 0xFF),
            mosTemp = temps[0],
            t1 = temps[1],
            t2 = temps[2],
            t3 = temps[3],
            t4 = temps[4],
            t5 = temps[5],
            cells = cells,
            minIndex = minIdx,
            maxIndex = maxIdx,
            minV = minV,
            maxV = maxV,
            charging = chargingNow,
            discharging = dischargingNow,
            balancing = (f[201].toInt() and 0xFF) == 1,
            heating = (f[215].toInt() and 0xFF) == 1,
            alarmMask = u32(f, 166)
        )
    }

    fun fmt(value: Double, digits: Int): String =
        String.format(Locale.US, "%." + digits + "f", value)

    fun tempText(value: Double): String {
        return if (value <= -50.0) "--" else fmt(value, 1)
    }
}

data class CellInfo(
    val voltage: Double,
    val current: Double,
    val soc: Int,
    val remainingAh: Double,
    val fullAh: Double,
    val cycles: Int,
    val soh: Int,
    val mosTemp: Double,
    val t1: Double,
    val t2: Double,
    val t3: Double,
    val t4: Double,
    val t5: Double,
    val cells: List<Double>,
    val minIndex: Int,
    val maxIndex: Int,
    val minV: Double,
    val maxV: Double,
    val charging: Boolean,
    val discharging: Boolean,
    val balancing: Boolean,
    val heating: Boolean,
    val alarmMask: Long
) {
    val power: Double get() = voltage * current
    val delta: Double get() = (maxV - minV)
    val avgV: Double get() = if (cells.isEmpty()) 0.0 else cells.average()
    val enabledCount: Int get() = cells.size
    val remainingKwh: Double get() = voltage * remainingAh / 1000.0
    val fullKwh: Double get() = voltage * fullAh / 1000.0

    val hottest: Double
        get() {
            val list = listOf(mosTemp, t1, t2, t3, t4, t5).filter { it > -50.0 }
            return if (list.isEmpty()) 0.0 else list.max()
        }

    val tempAverage: Double
        get() {
            val list = listOf(t1, t2, t3, t4, t5).filter { it > -50.0 }
            return if (list.isEmpty()) 0.0 else list.average()
        }
}
