package com.beyondbridge.remote.rdp

internal fun shouldReconnectForVideoBlackout(
  tunnelDisconnected: Boolean,
  videoInfoReceived: Boolean,
  zeroVideoSeconds: Int,
  nowElapsedMs: Long,
  reconfigureDeadlineElapsedMs: Long,
): Boolean = tunnelDisconnected ||
  (videoInfoReceived && zeroVideoSeconds >= 8 && nowElapsedMs >= reconfigureDeadlineElapsedMs)
