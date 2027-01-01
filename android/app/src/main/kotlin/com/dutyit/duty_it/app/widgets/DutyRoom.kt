package com.dutyit.app.widgets

/**
 * How a week [height] dp high shares it among the dates, the bars and what stands under them, if
 * anything does. Before Android 12 the parts cannot be given a height, and are not [isFree]: they
 * are as high as the layouts have them.
 */
internal class DutyRoom(height: Int, isUnder: Boolean, val isFree: Boolean) {
    val date = if (!isFree || height < 50) 14f else if (height < 70) 16f else 19f
    val dateText = if (date < 15) 11f else if (date < 17) 11.5f else 13f

    var bar = if (isFree) (height * 0.43f).coerceIn(17f, 34f) else 20f
        private set
    var lines = 0
        private set

    /** How high one is. */
    var line = 0f
        private set

    /** Too low for letters, a line only tells that something is on. */
    var hasLetters = true
        private set

    init {
        if (isUnder) share(height - date - 1)
    }

    private fun share(rest: Float) {
        line = if (!isFree || date in 15f..17f) 13f else if (date < 15) 12f else 15f
        lines = ((rest - bar) / (line + GAP)).toInt().coerceAtMost(2)
        if (lines > 0) return
        lines = 1
        // The bars give way, but not for more than they can do without.
        val lower = rest - line - GAP
        if (isFree && lower >= LEAST_BAR) {
            bar = lower
        } else {
            hasLetters = false
            line = if (isFree) (rest - bar - GAP).coerceIn(2f, 6f) else 4f
        }
    }

    /** What stands above the lines. */
    val top: Float get() = date + 1 + bar

    /** What the lines take, each with a gap over it. */
    val under: Float get() = lines * (line + GAP)

    /** Sized so that "D", "교" and "D12" weigh the same. */
    fun letter(text: String): Float = bar * 0.6f * letterShare(text)

    companion object {
        /** As widget_duty_line has it. */
        private const val GAP = 1.5f

        /** Any lower, and the letter in a bar cannot be read. */
        private const val LEAST_BAR = 14f

        /** How much of the size of a single Latin letter those of [text] get. */
        fun letterShare(text: String): Float {
            val isHangul = text.any { it.code >= 0x1100 }
            return when (text.codePointCount(0, text.length)) {
                1 -> if (isHangul) 0.875f else 1f
                2 -> if (isHangul) 0.75f else 0.8125f
                else -> if (isHangul) 0.625f else 0.6875f
            }
        }
    }
}
