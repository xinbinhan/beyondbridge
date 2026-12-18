package com.beyondbridge.remote.rdp

import kotlinx.serialization.json.*

internal data class ScreenPickerItem(
  val id: String, val title: String, val kind: String, val isCurrent: Boolean,
  val thumbnail: String? = null, val previewState: String = "none",
)
internal data class ScreenPickerGroup(val id: Long, val title: String, val items: List<ScreenPickerItem>)
internal data class ScreenPickerState(
  val requestId: String = "", val loading: Boolean = false, val selecting: Boolean = false,
  val groups: List<ScreenPickerGroup> = emptyList(), val error: String? = null, val selected: Boolean = false,
)

internal object ScreenPickerProtocol {
  const val MAX_RESPONSE_BYTES = 768 * 1024
  fun request(id: String, displayId: Long? = null, spaceId: String? = null): ByteArray {
    require(id.isNotBlank() && id.length <= 64)
    require(displayId == null || displayId in 1..0xFFFFFFFFL)
    require(displayId == null || spaceId?.toULongOrNull() != null)
    return buildJsonObject {
      put("requestId", id)
      put("action", if (displayId == null) "list" else "select")
      if (displayId != null) { put("displayId", displayId); put("spaceId", spaceId!!) }
    }.toString().toByteArray(Charsets.UTF_8)
  }

  fun parse(data: ByteArray): ScreenPickerState {
    require(data.size <= MAX_RESPONSE_BYTES)
    val root = Json.parseToJsonElement(data.toString(Charsets.UTF_8)).jsonObject
    val id = root["requestId"]?.jsonPrimitive?.content.orEmpty()
    require(id.isNotBlank() && id.length <= 64)
    var imageBudget = 400_000
    val seenDisplays = mutableSetOf<Long>()
    val groups = root["groups"]?.jsonArray.orEmpty().take(8).mapNotNull { value ->
      val group = value.jsonObject
      val displayId = group["id"]?.jsonPrimitive?.longOrNull ?: return@mapNotNull null
      if (displayId !in 1..0xFFFFFFFFL || !seenDisplays.add(displayId)) return@mapNotNull null
      val seen = mutableSetOf<String>()
      val items = group["items"]?.jsonArray.orEmpty().take(16).mapNotNull item@{ entry ->
        val item = entry.jsonObject
        val spaceId = item["id"]?.jsonPrimitive?.content ?: return@item null
        if (spaceId.toULongOrNull() == null || !seen.add(spaceId)) return@item null
        val image = item["thumbnail"]?.jsonPrimitive?.content?.takeIf { it.length <= 40_000 && it.length <= imageBudget }
        imageBudget -= image?.length ?: 0
        ScreenPickerItem(
          id = spaceId, title = item["title"]?.jsonPrimitive?.content.orEmpty().take(80),
          kind = item["kind"]?.jsonPrimitive?.content.orEmpty().take(20),
          isCurrent = item["isCurrent"]?.jsonPrimitive?.booleanOrNull == true,
          thumbnail = image, previewState = if (image == null) "none" else item["previewState"]?.jsonPrimitive?.content.orEmpty(),
        )
      }
      ScreenPickerGroup(displayId, group["title"]?.jsonPrimitive?.content.orEmpty().take(80), items)
    }
    return ScreenPickerState(requestId = id, groups = groups,
      error = root["error"]?.jsonPrimitive?.contentOrNull?.take(200),
      selected = root["selected"]?.jsonPrimitive?.booleanOrNull == true)
  }
}
