package com.beyondbridge.remote.rdp

import java.nio.ByteBuffer

internal data class ResumeUnlockReply(val query: Long, val state: Int) {
  fun permitsUnlock(expectedQuery: Long, foreground: Boolean, nowMs: Long, deadlineMs: Long): Boolean =
    query > 0 && query == expectedQuery && foreground && nowMs <= deadlineMs && state == 1

  companion object {
    fun parse(payload: ByteArray): ResumeUnlockReply? {
      if (payload.size != 9) return null
      val state = payload[8].toInt() and 0xff
      if (state !in 0..2) return null
      return ResumeUnlockReply(ByteBuffer.wrap(payload, 0, 8).long, state)
    }
  }
}
