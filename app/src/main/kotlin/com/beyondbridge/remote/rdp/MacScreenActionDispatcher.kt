package com.beyondbridge.remote.rdp

import com.beyondbridge.remote.model.ConnectionProfile

/** The UI uses live peer OS metadata. The engine's connect-time profile may be stale. */
internal class MacScreenActionDispatcher(private val send: (Int, ByteArray) -> Unit) {
  fun dispatch(profile: ConnectionProfile?, extendDisplay: Boolean, action: Int): Boolean {
    require(action == DirectStreamProtocol.SPECIAL_NEXT_SPACE ||
      action == DirectStreamProtocol.SPECIAL_NEXT_PHYSICAL_DISPLAY)
    if (profile == null || extendDisplay) return false
    send(DirectStreamProtocol.MSG_SPECIAL_ACTION, byteArrayOf(action.toByte()))
    return true
  }
}
