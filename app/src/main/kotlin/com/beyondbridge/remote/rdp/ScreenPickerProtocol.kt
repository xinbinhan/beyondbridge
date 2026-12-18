package com.beyondbridge.remote.rdp

import org.json.JSONObject

internal data class ScreenPickerItem(
  val id: String, val title: String, val kind: String, val isCurrent: Boolean,
  val thumbnail: String? = null, val previewState: String = "none",
)
internal data class ScreenPickerGroup(val id: Long, val title: String, val items: List<ScreenPickerItem>, val isVirtual: Boolean = false)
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
    val request = JSONObject().put("requestId", id).put("action", if (displayId == null) "list" else "select")
    if (displayId != null) request.put("displayId", displayId).put("spaceId", spaceId!!)
    return request.toString().toByteArray(Charsets.UTF_8)
  }

  fun parse(data: ByteArray): ScreenPickerState {
    require(data.size <= MAX_RESPONSE_BYTES)
    val root = JSONObject(data.toString(Charsets.UTF_8))
    val id = root.getString("requestId")
    require(id.isNotBlank() && id.length <= 64)
    var imageBudget = 400_000
    val seenDisplays = mutableSetOf<Long>()
    val groups = buildList {
      val rawGroups = root.optJSONArray("groups")
      for (index in 0 until minOf(rawGroups?.length() ?: 0, 8)) {
        val group = rawGroups!!.getJSONObject(index)
        val displayId = group.opt("id")?.toString()?.toLongOrNull() ?: continue
        if (displayId !in 1..0xFFFFFFFFL || !seenDisplays.add(displayId)) continue
        val seen = mutableSetOf<String>()
        val items = buildList {
          val rawItems = group.optJSONArray("items")
          for (itemIndex in 0 until minOf(rawItems?.length() ?: 0, 16)) {
            val item = rawItems!!.getJSONObject(itemIndex)
            val spaceId = item.opt("id") as? String ?: continue
            if (spaceId.toULongOrNull() == null || !seen.add(spaceId)) continue
            val image = (item.opt("thumbnail") as? String)?.takeIf { it.length <= 40_000 && it.length <= imageBudget }
            imageBudget -= image?.length ?: 0
            add(ScreenPickerItem(
              id = spaceId, title = item.optString("title", "").take(80),
              kind = item.optString("kind", "").take(20), isCurrent = item.optBoolean("isCurrent", false),
              thumbnail = image, previewState = if (image == null) "none" else item.optString("previewState", "none"),
            ))
          }
        }
        add(ScreenPickerGroup(displayId, group.optString("title", "").take(80), items, group.optBoolean("isVirtual", false)))
      }
    }
    return ScreenPickerState(requestId = id, groups = groups,
      error = (root.opt("error") as? String)?.take(200), selected = root.optBoolean("selected", false))
  }
}
