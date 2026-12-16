package com.beyondbridge.remote.rdp

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class VideoBlackoutPolicyTest {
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
