package com.beyondbridge.remote.rdp

import java.nio.ByteBuffer
import org.junit.Assert.*
import org.junit.Test

class ResumeUnlockReplyTest {
  private fun reply(id: Long = 42, state: Int = 1) =
    ResumeUnlockReply.parse(ByteBuffer.allocate(9).putLong(id).put(state.toByte()).array())!!

  @Test fun onlyMatchingForegroundLockedReplyPermitsUnlock() {
    assertTrue(reply().permitsUnlock(42, true, 100, 3000))
    assertFalse(reply().permitsUnlock(43, true, 100, 3000))
    assertFalse(reply().permitsUnlock(42, false, 100, 3000))
    assertFalse(reply().permitsUnlock(42, true, 3001, 3000))
    assertFalse(reply().permitsUnlock(0, true, 100, 3000))
  }

  @Test fun unlockedAndColdBootLoginNeverPermitPasswordSubmission() {
    for (state in listOf(0, 2)) assertFalse(reply(state = state).permitsUnlock(42, true, 100, 3000))
    assertNull(ResumeUnlockReply.parse(ByteArray(8)))
    assertNull(ResumeUnlockReply.parse(ByteBuffer.allocate(9).putLong(42).put(3.toByte()).array()))
  }
}
