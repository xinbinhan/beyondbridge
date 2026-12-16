package com.beyondbridge.remote.input

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WindowFocusEvaluatorTest {
  @Test
  fun allowsInterceptOnlyWhenRdpApplicationWindowIsFocused() {
    val ownPkg = "com.beyondbridge.remote"
    val windows = listOf(
      WindowFocusSnapshot(isFocused = false, isApplicationWindow = false, packageName = null),
      WindowFocusSnapshot(isFocused = true, isApplicationWindow = true, packageName = ownPkg),
    )

    assertTrue(WindowFocusEvaluator.isRdpWindowFocused(ownPkg, windows))
  }

  @Test
  fun blocksInterceptWhenFreeformPopupWindowOrImeHasFocus() {
    val ownPkg = "com.beyondbridge.remote"

    // Popup app in freeform mode takes focus while BEYONDBRIDGE RDP stays visible underneath
    val termuxPopupFocused = listOf(
      WindowFocusSnapshot(isFocused = true, isApplicationWindow = true, packageName = "com.termux"),
      WindowFocusSnapshot(isFocused = false, isApplicationWindow = true, packageName = ownPkg),
    )
    assertFalse(WindowFocusEvaluator.isRdpWindowFocused(ownPkg, termuxPopupFocused))

    // Even if OS reports multiple focused windows (multi-focus), any non-RDP focused window blocks
    val multiFocused = listOf(
      WindowFocusSnapshot(isFocused = true, isApplicationWindow = true, packageName = ownPkg),
      WindowFocusSnapshot(isFocused = true, isApplicationWindow = false, packageName = "com.samsung.honeyboard"),
    )
    assertFalse(WindowFocusEvaluator.isRdpWindowFocused(ownPkg, multiFocused))

    // Secure / unexposed popup window (null packageName) must also block intercept
    val securePopupFocused = listOf(
      WindowFocusSnapshot(isFocused = true, isApplicationWindow = true, packageName = null),
    )
    assertFalse(WindowFocusEvaluator.isRdpWindowFocused(ownPkg, securePopupFocused))
  }
}
