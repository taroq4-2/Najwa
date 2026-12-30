package org.najwa.core

/**
 * The same numbers for the same seed, on every phone and on both platforms: SplitMix64, with Swift's own way of drawing
 * below a bound and of shuffling, so that a challenge or a design made on an iPhone opens here as it was made.
 */
class SeededRandom(seed: ULong) {
    private var state = seed + 0x9E3779B97F4A7C15uL
    fun next(): ULong {
        state += 0x9E3779B97F4A7C15uL
        var z = state
        z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
        z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
        return z xor (z shr 31)
    }
    /** 0 until [bound], evenly. */
    fun below(bound: Int): Int {
        require(bound > 0)
        val b = bound.toULong()
        var r = next()
        var low = r * b
        if(low < b) {
            val t = (0uL - b) % b
            while(low < t) { r = next(); low = r * b }
        }
        return high(r, b).toInt()
    }
    /** The upper half of the full product; [b] is small, so two steps are enough. */
    private fun high(a: ULong, b: ULong): ULong {
        val mask = 0xFFFFFFFFuL
        val lo = (a and mask) * b
        val hi = (a shr 32) * b + (lo shr 32)
        return hi shr 32
    }
}
fun <T> List<T>.shuffledBy(rng: SeededRandom): List<T> {
    val out = toMutableList()
    var amount = out.size
    var i = 0
    while(amount > 1) {
        val j = i + rng.below(amount)
        amount--
        val x = out[i]; out[i] = out[j]; out[j] = x
        i++
    }
    return out
}
fun <T> List<T>.pickBy(rng: SeededRandom): T? = if(isEmpty()) null else this[rng.below(size)]
