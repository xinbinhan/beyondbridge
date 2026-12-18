package com.beyondbridge.remote.rdp

import java.io.File
import java.security.MessageDigest
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject

internal object ScreenPickerPreviewMerge {
  fun merge(current: List<ScreenPickerGroup>, cached: List<ScreenPickerGroup>): List<ScreenPickerGroup> =
    current.map { group ->
      val old = cached.firstOrNull { it.id == group.id && it.isVirtual == group.isVirtual }
      group.copy(items = group.items.map { item ->
        val image = old?.items?.firstOrNull { it.id == item.id && it.kind == item.kind }?.thumbnail
        if (item.thumbnail == null && image != null) item.copy(thumbnail = image, previewState = "cached") else item
      })
    }
}

internal class ScreenPickerPreviewCache(private val directory: File) {
  private fun file(key: String) = File(directory,
    MessageDigest.getInstance("SHA-256").digest(key.toByteArray()).joinToString("") { "%02x".format(it) } + ".json")
  fun read(key: String): List<ScreenPickerGroup> = runCatching {
    val path = file(key)
    if (!path.isFile || path.length() > ScreenPickerProtocol.MAX_RESPONSE_BYTES ||
      System.currentTimeMillis() - path.lastModified() > 7L * 24 * 3600 * 1000) return emptyList()
    ScreenPickerProtocol.parse(AtomicFile(path).readFully()).groups
  }.getOrDefault(emptyList())
  fun write(key: String, groups: List<ScreenPickerGroup>) {
    if (groups.none { it.items.any { item -> item.thumbnail != null } }) return
    runCatching {
      directory.mkdirs()
      val raw = JSONArray()
      groups.forEach { group ->
        val items = JSONArray()
        group.items.forEach { item ->
          items.put(JSONObject().put("id", item.id).put("title", item.title).put("kind", item.kind)
            .put("isCurrent", false).put("previewState", "cached").apply {
              item.thumbnail?.let { put("thumbnail", it) }
            })
        }
        raw.put(JSONObject().put("id", group.id).put("title", group.title)
          .put("isVirtual", group.isVirtual).put("items", items))
      }
      val bytes = JSONObject().put("requestId", "cache").put("groups", raw).toString().toByteArray()
      if (bytes.size > ScreenPickerProtocol.MAX_RESPONSE_BYTES) return
      val atomic = AtomicFile(file(key))
      val stream = atomic.startWrite()
      try { stream.write(bytes); atomic.finishWrite(stream) }
      catch (error: Throwable) { atomic.failWrite(stream); throw error }
      directory.listFiles()?.filter { it.extension == "json" }?.sortedByDescending { it.lastModified() }
        ?.drop(16)?.forEach { it.delete() }
    }
  }
}
