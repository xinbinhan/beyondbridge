package com.beyondbridge.remote.ui.session

import android.view.KeyEvent
import com.beyondbridge.remote.input.AccessoryKeyAction
import com.beyondbridge.remote.input.AccessoryKeyController
import kotlin.math.abs

internal fun browserNavigationChord(isMacOsHost: Boolean, forward: Boolean): AccessoryKeyAction.KeyChord =
  AccessoryKeyAction.KeyChord(
    if (isMacOsHost) listOf(KeyEvent.KEYCODE_META_LEFT, if (forward) KeyEvent.KEYCODE_RIGHT_BRACKET else KeyEvent.KEYCODE_LEFT_BRACKET)
    else listOf(KeyEvent.KEYCODE_ALT_LEFT, if (forward) KeyEvent.KEYCODE_DPAD_RIGHT else KeyEvent.KEYCODE_DPAD_LEFT),
  )

internal fun sendBrowserNavigation(controller: AccessoryKeyController, isMacOsHost: Boolean, forward: Boolean) {
  // Navigation is a complete shortcut, not a held key or an Android Back action.
  val token = controller.beginPending(browserNavigationChord(isMacOsHost, forward))
  controller.completeReleaseOrTap(token)
}

/** Keep every visible orb reachable, including after the IME reduces available height. */
internal fun resolveSessionButtonPositions(
  bounds: FloatingButtonBoundsPx,
  requested: Map<FloatingSessionButton, Pair<Float, Float>>,
  separation: Float,
  anchor: FloatingSessionButton?,
): Map<FloatingSessionButton, Pair<Float, Float>> {
  val result = linkedMapOf<FloatingSessionButton, Pair<Float, Float>>()
  val step = separation.coerceAtLeast(1f)
  val order = requested.keys.sortedBy { if (it == anchor) -1 else it.ordinal }
  for (id in order) {
    val wanted = requested.getValue(id).let { bounds.clampPoint(it.first, it.second) }
    fun free(p: Pair<Float, Float>) = result.values.all {
      abs(p.first - it.first) >= step - 0.1f || abs(p.second - it.second) >= step - 0.1f
    }
    if (free(wanted)) { result[id] = wanted; continue }
    val xs = mutableListOf(wanted.first, bounds.minX, bounds.maxX)
    val ys = mutableListOf(wanted.second, bounds.minY, bounds.maxY)
    result.values.forEach { p ->
      xs.addAll(listOf(p.first - step, p.first + step))
      ys.addAll(listOf(p.second - step, p.second + step))
    }
    // A grid provides a fallback on short landscape viewports where a column cannot fit.
    var x = bounds.maxX
    while (x >= bounds.minX) { xs.add(x); x -= step }
    var y = bounds.minY
    while (y <= bounds.maxY) { ys.add(y); y += step }
    val candidates = xs.distinct().filter { it in bounds.minX..bounds.maxX }.flatMap { cx ->
      ys.distinct().filter { it in bounds.minY..bounds.maxY }.map { cy -> cx to cy }
    }
    result[id] = candidates.filter(::free).minByOrNull {
      val dx = it.first - wanted.first; val dy = it.second - wanted.second
      dx * dx + dy * dy
    } ?: wanted
  }
  return result
}
