package com.beyondbridge.remote.ui.session

import org.junit.Assert.*
import org.junit.Test

class SessionTransitionPolicyTest {
  @Test fun focusAloneAndOldFrameCannotDismissCurrentCover() {
    assertFalse(isFullscreenTransitionFrameReady(12, 0))
    assertFalse(isFullscreenTransitionFrameReady(12, 11))
    assertTrue(isFullscreenTransitionFrameReady(12, 12))
    assertTrue(isFullscreenTransitionFrameReady(null, 0))
  }

  @Test fun preferFreshLiveFrameButFallBackAfterLongDockedStay() {
    assertTrue(hasFreshDockedFrame(true, 10_000, 10_500))
    assertTrue(hasFreshDockedFrame(true, 10_000, 11_500))
    assertFalse(hasFreshDockedFrame(true, 10_000, 11_501))
    assertFalse(hasFreshDockedFrame(false, 10_000, 10_500))
    assertFalse(hasFreshDockedFrame(true, 0, 10_500))
    assertFalse(hasFreshDockedFrame(true, 10_000, 9_999))
  }
}
