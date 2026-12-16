package com.beyondbridge.remote.migration

import android.content.Context
import java.io.File
import java.nio.file.Files

/** Same-UID preparation for the transitional APK; cross-package import is explicit and encrypted. */
object BrandStorageMigration {
  const val LEGACY_PACKAGE = "com.ldq.rdp"
  const val LEGACY_SECRET_ALIAS = "ldq_profile_secret_aes_v1"
  fun canonicalPreferenceName(value: String): String = value.replace("ldq", "beyondbridge").replace("Ldq", "BeyondBridge").replace("LDQ", "BEYONDBRIDGE")

  fun prepare(context: Context) {
    val target = File(context.filesDir, "beyondbridge-tunnel")
    val old = File(context.filesDir, "ldq-tunnel")
    if (old.isDirectory && !Files.isSymbolicLink(old.toPath())) {
      old.walkTopDown().filter { it.isFile && !Files.isSymbolicLink(it.toPath()) }.forEach { source ->
        val dest = File(target, source.relativeTo(old).path)
        if (!dest.exists()) { dest.parentFile!!.mkdirs(); source.copyTo(dest) }
      }
    }
    val marker = context.getSharedPreferences("beyondbridge_migration", Context.MODE_PRIVATE)
    if (marker.getBoolean("same_uid_prepared", false)) return
    val prefsDir = File(context.applicationInfo.dataDir, "shared_prefs")
    prefsDir.listFiles()?.filter { it.extension == "xml" && it.nameWithoutExtension.contains("ldq", ignoreCase = true) }?.forEach { source ->
      val oldName = source.nameWithoutExtension
      val destination = context.getSharedPreferences(canonicalPreferenceName(oldName), Context.MODE_PRIVATE)
      val edit = destination.edit()
      context.getSharedPreferences(oldName, Context.MODE_PRIVATE).all.forEach { (key, value) ->
        val canonical = canonicalPreferenceName(key)
        if (!destination.contains(canonical)) putPreference(edit, canonical, value)
      }
      check(edit.commit()) { "无法迁移应用设置，请保留旧版后重试" }
    }
    marker.edit().putBoolean("same_uid_prepared", true).commit()
  }

  internal fun putPreference(editor: android.content.SharedPreferences.Editor, key: String, value: Any?) {
    when (value) {
      is String -> editor.putString(key, value)
      is Boolean -> editor.putBoolean(key, value)
      is Int -> editor.putInt(key, value)
      is Long -> editor.putLong(key, value)
      is Float -> editor.putFloat(key, value)
      is Set<*> -> editor.putStringSet(key, value.filterIsInstance<String>().toSet())
    }
  }
}
