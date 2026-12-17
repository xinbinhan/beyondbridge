package com.beyondbridge.remote.rdp

import org.junit.Assert.*
import org.junit.Test

class SurfacePresentationTrackerTest {
  @Test fun queuedFrameDoesNotConfirmPresentation() {
    val tracker = SurfacePresentationTracker<Any>()
    val surface = Any()
    tracker.bind(surface)
    tracker.submitted(surface, 10)
    assertNull(tracker.presented(9))
    assertSame(surface, tracker.presented(10))
    assertNull(tracker.presented(10))
  }

  @Test fun oldSurfaceCallbacksCannotRemoveNewSurfaceCover() {
    val tracker = SurfacePresentationTracker<Any>()
    val old = Any()
    val current = Any()
    tracker.bind(old)
    tracker.submitted(old, 10)
    tracker.bind(current)
    tracker.submitted(old, 11)
    assertNull(tracker.presented(10))
    assertNull(tracker.presented(11))
    tracker.submitted(current, 12)
    assertSame(current, tracker.presented(12))
  }

  @Test fun decoderResetOnSameSurfaceRequiresNewPresentedFrame() {
    val tracker = SurfacePresentationTracker<Any>()
    val surface = Any()
    tracker.bind(surface)
    tracker.submitted(surface, 10)
    tracker.bind(null)
    tracker.bind(surface)
    assertNull(tracker.presented(10))
    tracker.submitted(surface, 20)
    assertSame(surface, tracker.presented(20))
  }

  @Test fun delayedCallbacksHaveBoundedPendingStorage() {
    val tracker = SurfacePresentationTracker<Any>()
    val surface = Any()
    tracker.bind(surface)
    repeat(100) { tracker.submitted(surface, it.toLong()) }
    assertNull(tracker.presented(0))
    assertSame(surface, tracker.presented(99))
  }
}
