package com.beyondbridge.remote.input

data class KeyboardViewportOcclusion(val bottomPx: Float, val targetPx: Float, val sourcePx: Float)

/** A Compose keyboard does not contribute OS IME insets; measure its real footprint. */
fun resolveKeyboardViewportOcclusion(
  imeBottomPx: Float,
  imeTargetPx: Float,
  imeSourcePx: Float,
  computerKeyboardVisible: Boolean,
  computerKeyboardHeightPx: Int,
): KeyboardViewportOcclusion {
  if (computerKeyboardVisible && computerKeyboardHeightPx > 0) {
    val height = maxOf(computerKeyboardHeightPx.toFloat(), imeBottomPx, imeTargetPx)
    return KeyboardViewportOcclusion(height, height, height)
  }
  return KeyboardViewportOcclusion(imeBottomPx, imeTargetPx, imeSourcePx)
}
