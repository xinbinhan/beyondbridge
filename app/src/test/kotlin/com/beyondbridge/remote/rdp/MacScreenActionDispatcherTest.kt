package com.beyondbridge.remote.rdp

import com.beyondbridge.remote.model.ConnectionProfile
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import org.junit.Assert.*
import org.junit.Test

class MacScreenActionDispatcherTest {
  @Test fun lateMacDiscoveryDoesNotDropTheActionBecauseOfStaleEngineMetadata() {
    for (staleOs in listOf("", "windows", "darwin")) {
      for (action in listOf(DirectStreamProtocol.SPECIAL_NEXT_SPACE, DirectStreamProtocol.SPECIAL_NEXT_PHYSICAL_DISPLAY)) {
        val wire = ByteArrayOutputStream()
        val sender = MacScreenActionDispatcher { type, bytes -> DirectStreamProtocol.writePacket(wire, type, bytes) }
        assertTrue(sender.dispatch(ConnectionProfile(name = "Mac", host = "127.0.0.1", hostOs = staleOs), false, action))
        val input = ByteArrayInputStream(wire.toByteArray())
        val packet = DirectStreamProtocol.readPacket(input)!!
        assertEquals(DirectStreamProtocol.MSG_SPECIAL_ACTION, packet.msgType)
        assertArrayEquals(byteArrayOf(action.toByte()), packet.payload)
        assertNull(DirectStreamProtocol.readPacket(input))
      }
    }
  }

  @Test fun disconnectedAndExtendedSessionsDoNotSendScreenActions() {
    var sends = 0
    val sender = MacScreenActionDispatcher { _, _ -> sends++ }
    assertFalse(sender.dispatch(null, false, DirectStreamProtocol.SPECIAL_NEXT_SPACE))
    assertFalse(sender.dispatch(ConnectionProfile(name = "Mac", host = "127.0.0.1", hostOs = "darwin"), true, DirectStreamProtocol.SPECIAL_NEXT_SPACE))
    assertEquals(0, sends)
  }
}
