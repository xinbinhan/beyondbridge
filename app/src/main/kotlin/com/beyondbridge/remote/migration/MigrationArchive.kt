package com.beyondbridge.remote.migration

import android.content.Context
import com.beyondbridge.remote.data.ProfileSecretCipher
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.SecureRandom
import java.util.Base64
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/** Password-encrypted, user-directed transfer between distinct Android application IDs. */
object MigrationArchive {
  private const val LIMIT = 16 * 1024 * 1024
  private val header = "BEYONDBRIDGE-MIGRATION-1\n".toByteArray()
  private val secrets = setOf("password", "unlockPassword", "token", "tunnelToken", "tunnelServerToken")
  private val allowedFiles = setOf("profiles.json", "relay_pool.json", "host_statuses_cache.json")

  private fun transform(value: Any?, cipher: ProfileSecretCipher, exporting: Boolean, field: String = ""): Any? = when (value) {
    is JSONObject -> JSONObject().also { out -> value.keys().forEach { key -> out.put(key, transform(value.get(key), cipher, exporting, key)) } }
    is JSONArray -> JSONArray().also { out -> for (i in 0 until value.length()) out.put(transform(value.get(i), cipher, exporting)) }
    is String -> when {
      exporting && value.startsWith(ProfileSecretCipher.PREFIX) -> cipher.decrypt(value).plaintext
      !exporting && field in secrets && value.isNotEmpty() -> cipher.encrypt(value)
      else -> value
    }
    else -> value
  }

  private fun key(password: CharArray, salt: ByteArray): SecretKeySpec {
    require(password.size >= 12) { "迁移密码至少 12 位" }
    val spec = PBEKeySpec(password, salt, 210_000, 256)
    try { return SecretKeySpec(SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded, "AES") }
    finally { spec.clearPassword() }
  }

  internal fun seal(bytes: ByteArray, password: CharArray): ByteArray {
    require(bytes.size <= LIMIT)
    val salt = ByteArray(16).also { SecureRandom().nextBytes(it) }
    val iv = ByteArray(12).also { SecureRandom().nextBytes(it) }
    val cipher = Cipher.getInstance("AES/GCM/NoPadding")
    cipher.init(Cipher.ENCRYPT_MODE, key(password, salt), GCMParameterSpec(128, iv))
    cipher.updateAAD(header)
    return header + salt + iv + cipher.doFinal(bytes)
  }

  internal fun open(bytes: ByteArray, password: CharArray): ByteArray {
    require(bytes.size in (header.size + 44)..(LIMIT + header.size + 44) && bytes.take(header.size).toByteArray().contentEquals(header)) { "不是有效的 BeyondBridge 迁移文件" }
    val cipher = Cipher.getInstance("AES/GCM/NoPadding")
    cipher.init(Cipher.DECRYPT_MODE, key(password, bytes.copyOfRange(header.size, header.size + 16)), GCMParameterSpec(128, bytes.copyOfRange(header.size + 16, header.size + 28)))
    cipher.updateAAD(header)
    return cipher.doFinal(bytes.copyOfRange(header.size + 28, bytes.size))
  }

  fun export(context: Context, password: CharArray): File {
    val secretCipher = ProfileSecretCipher.androidDefault()
    val output = ByteArrayOutputStream()
    ZipOutputStream(output).use { zip ->
      fun entry(name: String, bytes: ByteArray) {
        require(bytes.size <= LIMIT)
        zip.putNextEntry(ZipEntry(name)); zip.write(bytes); zip.closeEntry()
      }
      for (name in allowedFiles) {
        val file = File(context.filesDir, name)
        if (!file.isFile) continue
        require(file.length() <= LIMIT)
        val raw = file.readText()
        val json = if (raw.trimStart().startsWith("[")) JSONArray(raw) else JSONObject(raw)
        entry("files/$name", transform(json, secretCipher, true).toString().toByteArray())
      }
      val identityDir = File(context.filesDir, "beyondbridge-tunnel")
      identityDir.listFiles()?.filter { it.isFile && it.extension == "json" }?.forEach {
        entry("files/beyondbridge-tunnel/${it.name}", it.readBytes())
      }
      val preferences = JSONObject()
      File(context.applicationInfo.dataDir, "shared_prefs").listFiles()?.filter { it.extension == "xml" && !it.name.contains("ldq", ignoreCase = true) }?.forEach { file ->
        val values = JSONObject()
        context.getSharedPreferences(file.nameWithoutExtension, Context.MODE_PRIVATE).all.forEach { (key, value) ->
          val type = when (value) { is Boolean -> "bool"; is Int -> "int"; is Long -> "long"; is Float -> "float"; is Set<*> -> "set"; else -> "string" }
          values.put(key, JSONObject().put("type", type).put("value", if (value is Set<*>) JSONArray(value.toList()) else value))
        }
        preferences.put(file.nameWithoutExtension, values)
      }
      entry("preferences.json", preferences.toString().toByteArray())
    }
    val dir = File(context.cacheDir, "migration").apply { mkdirs() }
    dir.listFiles()?.forEach { it.delete() }
    return File(dir, "BeyondBridge-settings.bbmigration").also { it.writeBytes(seal(output.toByteArray(), password)) }
  }

  internal fun readEntries(bytes: ByteArray): Map<String, ByteArray> {
    val entries = linkedMapOf<String, ByteArray>()
    var total = 0
    ZipInputStream(ByteArrayInputStream(bytes)).use { zip ->
      while (true) {
        val item = zip.nextEntry ?: break
        val name = item.name
        require(!item.isDirectory && !name.contains("..") && !name.contains('\\') && !entries.containsKey(name) && entries.size < 100) { "迁移文件含有不安全或重复的路径" }
        require(name == "preferences.json" || (name.startsWith("files/") && name.removePrefix("files/") in allowedFiles) || name.matches(Regex("files/beyondbridge-tunnel/[A-Za-z0-9_.-]+\\.json"))) { "迁移文件含有不支持的内容" }
        val data = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        while (true) {
          val n = zip.read(buffer); if (n < 0) break
          total += n; require(total <= LIMIT) { "迁移文件过大" }; data.write(buffer, 0, n)
        }
        entries[name] = data.toByteArray()
      }
    }
    require(entries.containsKey("preferences.json")) { "迁移文件不完整" }
    return entries
  }

  fun importArchive(context: Context, encrypted: ByteArray, password: CharArray) {
    val entries = readEntries(open(encrypted, password))
    val secretCipher = ProfileSecretCipher.androidDefault()
    // Validate every JSON document and encrypt profile secrets before writing anything.
    val files = entries.filterKeys { it.startsWith("files/") }.mapValues { (name, data) ->
      val text = data.toString(Charsets.UTF_8)
      val json = if (text.trimStart().startsWith("[")) JSONArray(text) else JSONObject(text)
      if (name.removePrefix("files/") in allowedFiles) transform(json, secretCipher, false).toString().toByteArray() else data
    }
    val preferences = JSONObject(entries.getValue("preferences.json").toString(Charsets.UTF_8))
    val parsedPreferences = linkedMapOf<String, Map<String, Any>>()
    preferences.keys().forEach { name ->
      require(name.matches(Regex("[A-Za-z0-9_.-]+")))
      val values = preferences.getJSONObject(name)
      parsedPreferences[BrandStorageMigration.canonicalPreferenceName(name)] = values.keys().asSequence().associate { key ->
        val v = values.getJSONObject(key)
        BrandStorageMigration.canonicalPreferenceName(key) to when (v.getString("type")) {
          "bool" -> v.getBoolean("value"); "int" -> v.getInt("value"); "long" -> v.getLong("value"); "float" -> v.getDouble("value").toFloat()
          "set" -> v.getJSONArray("value").let { a -> (0 until a.length()).map { a.getString(it) }.toSet() }
          "string" -> v.getString("value"); else -> error("未知设置类型")
        }
      }
    }
    // Keep an app-private rollback copy when an import replaces existing settings.
    val backup = File(context.noBackupFilesDir, "migration-backup-${System.currentTimeMillis()}").apply { mkdirs() }
    val originalFiles = files.keys.associateWith { name ->
      val target = File(context.filesDir, name.removePrefix("files/"))
      require(!target.exists() || target.isFile) { "目标配置不是普通文件" }
      require(!target.exists() || target.length() <= LIMIT)
      if (target.isFile) target.readBytes().also { previous ->
        File(backup, name).apply { parentFile!!.mkdirs(); writeBytes(previous) }
      } else null
    }
    val originalPreferences = parsedPreferences.keys.associateWith { context.getSharedPreferences(it, Context.MODE_PRIVATE).all.toMap() }
    fun writeFile(name: String, bytes: ByteArray) {
      val target = File(context.filesDir, name.removePrefix("files/"))
      target.parentFile!!.mkdirs()
      val staged = File(target.parentFile, "${target.name}.migration.tmp")
      try { staged.writeBytes(bytes); check(staged.renameTo(target)) { "写入设置失败" } }
      finally { staged.delete() }
    }
    try {
      files.forEach { (name, data) -> writeFile(name, data) }
      parsedPreferences.forEach { (name, values) ->
        val editor = context.getSharedPreferences(name, Context.MODE_PRIVATE).edit()
        values.forEach { (key, value) -> BrandStorageMigration.putPreference(editor, key, value) }
        check(editor.commit()) { "保存迁移设置失败" }
      }
    } catch (error: Exception) {
      originalFiles.forEach { (name, bytes) ->
        runCatching { if (bytes == null) File(context.filesDir, name.removePrefix("files/")).delete() else writeFile(name, bytes) }.onFailure { error.addSuppressed(it) }
      }
      originalPreferences.forEach { (name, values) ->
        runCatching {
          val editor = context.getSharedPreferences(name, Context.MODE_PRIVATE).edit().clear()
          values.forEach { (key, value) -> BrandStorageMigration.putPreference(editor, key, value) }
          check(editor.commit())
        }.onFailure { error.addSuppressed(it) }
      }
      throw error
    }
  }
}
