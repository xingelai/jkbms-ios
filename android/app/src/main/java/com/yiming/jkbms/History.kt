package com.yiming.jkbms

import androidx.compose.runtime.mutableStateListOf

/** 一条历史采样：功率 / 电流 / 电压 / SOC / 温度 / 压差 */
data class Sample(
    val t: Long,
    val power: Double,
    val current: Double,
    val voltage: Double,
    val soc: Int,
    val temp: Double,
    val delta: Double
)

object History {
    val samples = mutableStateListOf<Sample>()
    private const val MAX_AGE_MS = 20 * 60 * 1000L

    fun push(s: Sample) {
        val last = samples.lastOrNull()
        if (last != null && s.t - last.t < 300) return
        samples.add(s)
        val cutoff = System.currentTimeMillis() - MAX_AGE_MS
        while (samples.size > 1 && samples.first().t < cutoff) samples.removeAt(0)
        while (samples.size > 4000) samples.removeAt(0)
    }

    fun clear() = samples.clear()
}
