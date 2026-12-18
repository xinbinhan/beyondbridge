package com.beyondbridge.remote.ui.session

/** Bounded heuristic for nested RDP's transient letterboxed frame, not content readiness. */
internal class ScreenSwitchFrameGate(private val startedAtMs: Long) {
  private var clearSamples = 0
  fun shouldRelease(nowMs: Long, letterboxed: Boolean?): Boolean {
    if (nowMs - startedAtMs >= 1_000L) return true
    clearSamples = if (letterboxed == false) clearSamples + 1 else 0
    return clearSamples >= 2
  }
}

internal fun hasScreenSwitchLetterbox(width: Int, height: Int, pixel: (Int, Int) -> Int): Boolean? {
  if (width < 16 || height < 32) return null
  fun black(color: Int): Boolean =
    ((color shr 16) and 255) < 24 && ((color shr 8) and 255) < 24 && (color and 255) < 24
  val xs = listOf(width / 6, width / 3, width / 2, width * 2 / 3, width * 5 / 6)
  val bands = listOf(height / 100, height * 3 / 100, height * 97 / 100, height * 99 / 100)
  val darkEdges = bands.all { y -> xs.count { black(pixel(it, y)) } >= 4 }
  val nonBlackCenter = xs.count { !black(pixel(it, height / 2)) } >= 2
  return darkEdges && nonBlackCenter
}
