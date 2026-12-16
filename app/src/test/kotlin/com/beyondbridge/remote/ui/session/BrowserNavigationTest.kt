package com.beyondbridge.remote.ui.session

import com.beyondbridge.remote.input.AccessoryKeyController
import org.junit.Assert.*
import org.junit.Test
import kotlin.math.abs

class BrowserNavigationTest {
  @Test fun navigationSendsCompleteWindowsAndMacChordsWithoutLeavingModifiersHeld() {
    for (mac in listOf(false, true)) for (forward in listOf(false, true)) {
      val sent = mutableListOf<Pair<Int, Boolean>>()
      val controller = AccessoryKeyController(sendKey = { key, down -> sent.add(key.code to down) }, sendText = { error("Navigation must use keys") })
      sendBrowserNavigation(controller, mac, forward)
      val modifier = if (mac) 0x5B else 0x38
      val key = if (mac) { if (forward) 0x1B else 0x1A } else { if (forward) 0x4D else 0x4B }
      assertEquals(listOf(modifier to true, key to true, key to false, modifier to false), sent)
      assertFalse(controller.currentHeldModifiers().hasAny())
    }
  }

  @Test fun fourButtonsStaySeparateWhenRotatingOrKeyboardShrinksViewport() {
    for ((width, height) in listOf(360f to 760f, 760f to 360f, 820f to 730f, 760f to 140f)) {
      val bounds = computeFloatingButtonBoundsPx(width, height, 42f, 8f)
      val requested = FloatingSessionButton.entries.associateWith { bounds.maxX to bounds.maxY }
      for (anchor in FloatingSessionButton.entries) {
        val actual = resolveSessionButtonPositions(bounds, requested, 50f, anchor)
        assertEquals(bounds.maxX to bounds.maxY, actual.getValue(anchor))
        actual.values.forEach { (x, y) -> assertTrue(x in bounds.minX..bounds.maxX && y in bounds.minY..bounds.maxY) }
        val points = actual.values.toList()
        for (i in points.indices) for (j in 0 until i) {
          assertTrue(abs(points[i].first - points[j].first) >= 49.9f || abs(points[i].second - points[j].second) >= 49.9f)
        }
      }
    }
  }
}
