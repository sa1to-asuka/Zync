package com.zync.app

/** Android thermal status plus battery temperature fallback, with hysteresis.
 * The battery sensor is not a measurement of the SoC temperature.
 */
internal class DenoiseThermalPolicy {
    private var paused = false

    fun update(status: Int, batteryCelsius: Float?): Decision {
        val temperature = batteryCelsius?.takeIf { it.isFinite() && it in -10f..80f }
        if (status >= 3 || (temperature != null && temperature >= 42f)) paused = true
        else if (paused && status <= 1 && (temperature == null || temperature <= 39.5f)) paused = false
        val duty = when {
            paused -> 0.0
            status >= 2 || (temperature != null && temperature >= 40.5f) -> .55
            status >= 1 || (temperature != null && temperature >= 39f) -> .8
            else -> 1.0
        }
        return Decision(paused, duty)
    }

    data class Decision(val pause: Boolean, val dutyCycle: Double) {
        fun restMs(computeMs: Long): Long = if (dutyCycle <= 0) 0
            else (computeMs * (1.0 / dutyCycle - 1.0)).toLong().coerceIn(0L, 15000L)
    }
}
