package com.beyondbridge.remote.rdp

/** Keeps queued frames separate from frames actually presented on the current output surface. */
internal class SurfacePresentationTracker<T : Any> {
  private var target: T? = null
  private var notified = false
  private val pending = linkedMapOf<Long, T>()

  @Synchronized fun bind(surface: T?) {
    target = surface
    notified = false
    pending.clear()
  }

  @Synchronized fun submitted(surface: T?, presentationTimeUs: Long) {
    if (surface == null || surface !== target || notified) return
    pending[presentationTimeUs] = surface
    while (pending.size > 64) pending.remove(pending.keys.first())
  }

  @Synchronized fun presented(presentationTimeUs: Long): T? {
    val surface = pending.remove(presentationTimeUs) ?: return null
    if (notified || surface !== target) return null
    notified = true
    pending.clear()
    return surface
  }
}
