package com.zync.app

/** Host JVM regression checks for the same policy compiled into Android. */
fun main() {
    val policy = DenoiseThermalPolicy()
    check(policy.update(0, 35f).dutyCycle == 1.0)
    check(policy.update(1, 35f).dutyCycle == .8)
    check(policy.update(0, 39.1f).dutyCycle == .8)
    check(policy.update(2, 35f).dutyCycle == .55)
    check(policy.update(0, 41f).dutyCycle == .55)
    check(policy.update(3, 35f).pause)
    check(policy.update(2, 35f).pause) // No oscillation at the pause threshold.
    check(!policy.update(1, 35f).pause)
    check(policy.update(0, 42.1f).pause)
    check(policy.update(0, 40f).pause)
    check(!policy.update(0, 39.5f).pause)
    check(policy.update(3, null).pause) // Android sensor works without battery data.
    check(!policy.update(0, null).pause)
    check(policy.update(0, Float.NaN).dutyCycle == 1.0)
    check(policy.update(0, -999f).dutyCycle == 1.0)
    check(policy.update(1, 35f).restMs(1000) == 250L)
    check(policy.update(0, 35f).restMs(1000) == 0L)
    println("Thermal policy: 17 checks passed")
}
