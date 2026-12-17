package com.beyondbridge.remote.rdp

import kotlin.math.roundToInt

internal data class VideoIntervalProgress(
  val receivedFrames: Long,
  val decodedFrames: Long,
  val receivedFps: Int,
  val decodedFps: Int,
) {
  // Liveness must use actual frame counts. A single frame over 1001ms is
  // healthy progress even though truncating 1 / 1.001 would report zero FPS.
  val receivedVideo: Boolean get() = receivedFrames > 0L
  val decodedVideo: Boolean get() = decodedFrames > 0L
}

internal fun sampleVideoInterval(
  receivedFrames: Long,
  decodedFrames: Long,
  elapsedSeconds: Double,
): VideoIntervalProgress {
  val received = receivedFrames.coerceAtLeast(0L)
  val decoded = decodedFrames.coerceAtLeast(0L)
  val seconds = elapsedSeconds.coerceAtLeast(0.001)
  return VideoIntervalProgress(
    receivedFrames = received,
    decodedFrames = decoded,
    receivedFps = (received / seconds).roundToInt().coerceAtLeast(0),
    decodedFps = (decoded / seconds).roundToInt().coerceAtLeast(0),
  )
}

internal fun shouldReconnectForVideoBlackout(
  tunnelDisconnected: Boolean,
  videoInfoReceived: Boolean,
  zeroVideoSeconds: Int,
  nowElapsedMs: Long,
  reconfigureDeadlineElapsedMs: Long,
): Boolean = tunnelDisconnected ||
  (videoInfoReceived && zeroVideoSeconds >= 8 && nowElapsedMs >= reconfigureDeadlineElapsedMs)
