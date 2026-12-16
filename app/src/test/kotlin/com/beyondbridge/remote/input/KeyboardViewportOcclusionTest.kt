package com.beyondbridge.remote.input

import org.junit.Assert.*
import org.junit.Test

class KeyboardViewportOcclusionTest {
  @Test fun customKeyboardCanPanWithoutSystemImeInsets() {
    val occlusion = resolveKeyboardViewportOcclusion(0f, 0f, 0f, true, 360)
    val phase = ImeViewportPanCalculator.resolveImeInsetsPhase(occlusion.bottomPx, occlusion.targetPx, occlusion.sourcePx, 0f, 0f)
    assertTrue(phase.isOpening)
    assertFalse(phase.isAnimating)
    assertEquals(360f, phase.fullImeHeightPx, 0f)
    assertEquals(1f, phase.progress, 0f)
    val pan = ImeViewportPanCalculator.computeTargetPanPx(
      containerHeightPx = 760f, desktopRectTopPx = 0f, desktopRectHeightPx = 760f,
      cursorY = 700, desktopHeight = 760, imeBottomPx = phase.fullImeHeightPx,
      pcBarHeightPx = 0f, currentPanPx = 0f, clearancePx = 64f, topSafePx = 12f,
    )
    assertTrue("Focused content must move above the full keyboard", pan > 0f)
    val manual = ImeViewportPanCalculator.applyManualPanStep(pan, 0f, -80f, 360f)
    assertTrue("Down button must reduce upward pan", pan + manual < pan)
  }

  @Test fun resizedPanelAndClosingUseCurrentMeasuredHeight() {
    assertEquals(220f, resolveKeyboardViewportOcclusion(0f, 0f, 0f, true, 220).bottomPx, 0f)
    assertEquals(0f, resolveKeyboardViewportOcclusion(0f, 0f, 0f, false, 360).bottomPx, 0f)
  }

  @Test fun systemImeAnimationIsPreservedWithoutCustomPanel() {
    val expected = KeyboardViewportOcclusion(120f, 400f, 0f)
    assertEquals(expected, resolveKeyboardViewportOcclusion(120f, 400f, 0f, false, 360))
    assertEquals(expected, resolveKeyboardViewportOcclusion(120f, 400f, 0f, true, 0))
  }

  @Test fun switchingKeyboardsDoesNotDropOcclusionBeforeImeCloses() {
    assertEquals(500f, resolveKeyboardViewportOcclusion(500f, 0f, 500f, true, 300).bottomPx, 0f)
  }
}
