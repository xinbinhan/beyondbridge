package com.beyondbridge.remote.ui.session

internal object SessionTransitionTiming {
  const val FRAME_SETTLE_MS = 64L
  const val COVER_FADE_MS = 180L
  const val COVER_TIMEOUT_MS = 8_000L
  const val FRESH_DOCK_SNAPSHOT_MS = 1_500L
}

internal fun isFullscreenTransitionFrameReady(snapshotId: Long?, renderedSnapshotId: Long): Boolean =
  snapshotId == null || snapshotId == renderedSnapshotId

internal fun hasFreshDockedFrame(rendered: Boolean, updatedMs: Long, nowMs: Long): Boolean =
  rendered && updatedMs > 0L && nowMs >= updatedMs &&
    nowMs - updatedMs <= SessionTransitionTiming.FRESH_DOCK_SNAPSHOT_MS
