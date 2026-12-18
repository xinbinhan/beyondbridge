package com.beyondbridge.remote.rdp

import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class ScreenPickerProtocolTest {
  @Test fun selectionKeepsDisplayAndUnsignedSpaceIdentity() {
    val data = ScreenPickerProtocol.request("screen-2", 0xFFFFFFFFL, "18446744073709551615")
    val request = Json.parseToJsonElement(data.toString(Charsets.UTF_8)).jsonObject
    assertEquals("select", request["action"]!!.jsonPrimitive.content)
    assertEquals(0xFFFFFFFFL, request["displayId"]!!.jsonPrimitive.long)
    assertEquals("18446744073709551615", request["spaceId"]!!.jsonPrimitive.content)
  }

  @Test fun malformedTargetsAndOversizedRepliesAreRejected() {
    assertThrows(IllegalArgumentException::class.java) { ScreenPickerProtocol.request("x", -1, "1") }
    assertThrows(IllegalArgumentException::class.java) { ScreenPickerProtocol.request("x", 1, "-1") }
    assertThrows(IllegalArgumentException::class.java) { ScreenPickerProtocol.parse(ByteArray(ScreenPickerProtocol.MAX_RESPONSE_BYTES + 1)) }
  }

  @Test fun distinctDisplayGroupsAndMissingPreviewRemainSelectable() {
    val response = """{"requestId":"screen-1","groups":[
      {"id":25,"title":"内置显示器","items":[{"id":"1","title":"桌面 1","kind":"desktop","isCurrent":true}]},
      {"id":88,"title":"外接显示器 1","items":[{"id":"40","title":"全屏应用 1","kind":"fullscreen","isCurrent":false}]}
    ]}"""
    val parsed = ScreenPickerProtocol.parse(response.toByteArray())
    assertEquals(listOf(25L, 88L), parsed.groups.map { it.id })
    assertTrue(parsed.groups.first().items.first().isCurrent)
    assertEquals("40", parsed.groups.last().items.first().id)
    assertNull(parsed.groups.last().items.first().thumbnail)
  }

  @Test fun duplicatedIdsCannotCreateDuplicateGridKeys() {
    val response = """{"requestId":"x","groups":[
      {"id":25,"items":[{"id":"1"},{"id":"1"},{"id":"-1"}]},
      {"id":25,"items":[]},{"id":0,"items":[]}
    ]}"""
    val parsed = ScreenPickerProtocol.parse(response.toByteArray())
    assertEquals(1, parsed.groups.size)
    assertEquals(1, parsed.groups.first().items.size)
  }

  @Test fun selectionAcknowledgementAndErrorsRetainRequestIdentity() {
    val selected = ScreenPickerProtocol.parse("""{"requestId":"screen-3","selected":true,"groups":[]}""".toByteArray())
    assertTrue(selected.selected)
    assertEquals("screen-3", selected.requestId)
    val error = ScreenPickerProtocol.parse("""{"requestId":"screen-4","error":"目标已移除"}""".toByteArray())
    assertEquals("目标已移除", error.error)
    assertFalse(error.selected)
  }
}
