package com.beyondbridge.remote.ui.session

import org.junit.Assert.*
import org.junit.Test

class ScreenSwitchFrameGateTest {
  @Test fun boundsDetectionAndWaitEvenForRealLetterboxedVideo() {
    assertEquals(true, hasScreenSwitchLetterbox(100, 200) { _, y -> if (y < 10 || y > 190) 0 else 0xffffff })
    assertEquals(false, hasScreenSwitchLetterbox(100, 200) { _, _ -> 0xffffff })
    assertEquals(false, hasScreenSwitchLetterbox(100, 200) { _, _ -> 0 })
    val gate = ScreenSwitchFrameGate(100)
    assertFalse(gate.shouldRelease(250, false))
    assertFalse(gate.shouldRelease(370, true))
    assertFalse(gate.shouldRelease(490, false))
    assertTrue(gate.shouldRelease(610, false))
    val video = ScreenSwitchFrameGate(100)
    assertFalse(video.shouldRelease(900, true))
    assertTrue(video.shouldRelease(1100, true))
    assertTrue(ScreenSwitchFrameGate(100).shouldRelease(1100, null))
  }
}
