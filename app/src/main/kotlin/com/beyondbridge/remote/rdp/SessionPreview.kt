package com.beyondbridge.remote.rdp

import android.graphics.Bitmap
import com.beyondbridge.remote.ui.session.computeCompactTransitionSnapshotSize

/** Owned copy: the capture surface/overlay may recycle its original as soon as it disconnects. */
internal fun copySessionPreview(bitmap: Bitmap): Bitmap? {
  if (bitmap.isRecycled) return null
  return runCatching {
    val (width, height) = computeCompactTransitionSnapshotSize(bitmap.width, bitmap.height, maxEdgePx = 1280)
    if (width == bitmap.width && height == bitmap.height) {
      bitmap.copy(Bitmap.Config.ARGB_8888, false)
    } else {
      Bitmap.createScaledBitmap(bitmap, width, height, true)
    }
  }.getOrNull()
}
