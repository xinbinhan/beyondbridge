package com.beyondbridge.remote.rdp

import org.junit.Assert.assertFalse
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class VideoBlackoutPolicyTest {
  @Test fun oneFramePerSlightlyDelayedTickIsProgressRatherThanBlackout() {
    // Matches the report: one 126KB IDR per second, with stats ticks about
    // 1001-1003ms apart. The old integer-truncated rate was always zero.
    for (seconds in listOf(1.001, 1.003, 1.3)) {
      val sample = sampleVideoInterval(1, 1, seconds)
      assertTrue(sample.receivedVideo)
      assertTrue(sample.decodedVideo)
      assertEquals(1, sample.receivedFps)
      assertEquals(1, sample.decodedFps)
    }
  }

  @Test fun livenessDoesNotDependOnRoundedDisplayRate() {
    val sample = sampleVideoInterval(1, 1, 3.0)
    assertEquals(0, sample.receivedFps)
    assertEquals(0, sample.decodedFps)
    assertTrue(sample.receivedVideo)
    assertTrue(sample.decodedVideo)
  }

  @Test fun receivedButUndecodedFramesAreNotTransportBlackout() {
    val sample = sampleVideoInterval(1, 0, 1.003)
    assertTrue(sample.receivedVideo)
    assertFalse(sample.decodedVideo)
  }

  @Test fun noFramesRemainARealStall() {
    val sample = sampleVideoInterval(0, 0, 1.003)
    assertFalse(sample.receivedVideo)
    assertFalse(sample.decodedVideo)
    assertEquals(0, sample.receivedFps)
    assertEquals(0, sample.decodedFps)
  }

  @Test fun connectedReconfigurationWaitsForBoundedRecovery() {
    assertFalse(shouldReconnectForVideoBlackout(false, true, 8, 8_000, 20_000))
    assertTrue(shouldReconnectForVideoBlackout(false, true, 20, 20_000, 20_000))
  }
  @Test fun realDisconnectNeverWaitsForVideoRecovery() {
    assertTrue(shouldReconnectForVideoBlackout(true, true, 0, 8_000, 20_000))
  }
  @Test fun ordinaryBlackoutAndRecoveredVideoKeepExistingBehavior() {
    assertTrue(shouldReconnectForVideoBlackout(false, true, 8, 8_000, 0))
    assertFalse(shouldReconnectForVideoBlackout(false, true, 0, 8_000, 0))
    assertFalse(shouldReconnectForVideoBlackout(false, false, 8, 8_000, 0))
  }
}
