package com.beyondbridge.remote.migration

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import android.content.pm.ApplicationInfo
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.beyondbridge.remote.data.ProfileSecretCipher
import java.io.File
import java.util.UUID
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class MigrationRoundTripTest {
  private class Fixture(base: Context) : ContextWrapper(base) {
    val root = File(base.cacheDir, "migration-test-${UUID.randomUUID()}").apply { mkdirs() }
    private val prefix = "migration_test_${UUID.randomUUID()}_"
    private val names = mutableSetOf<String>()
    override fun getFilesDir() = File(root, "files").apply { mkdirs() }
    override fun getCacheDir() = File(root, "cache").apply { mkdirs() }
    override fun getNoBackupFilesDir() = File(root, "no_backup").apply { mkdirs() }
    override fun getApplicationInfo() = ApplicationInfo(super.getApplicationInfo()).apply { dataDir = root.path }
    override fun getSharedPreferences(name: String, mode: Int): SharedPreferences {
      names.add(name)
      File(root, "shared_prefs/$name.xml").apply { parentFile!!.mkdirs(); createNewFile() }
      return super.getSharedPreferences(prefix + name, mode)
    }
    fun close() { names.forEach { super.deleteSharedPreferences(prefix + it) }; root.deleteRecursively() }
  }
  @Test fun encryptedTransferPreservesIdentityAndReencryptsPasswords() {
    val base = ApplicationProvider.getApplicationContext<Context>()
    val source = Fixture(base)
    val target = Fixture(base)
    try {
      val cipher = ProfileSecretCipher.androidDefault()
      val originalSecret = cipher.encrypt("private-node-key")
      File(source.filesDir, "profiles.json").writeText(JSONObject().put("token", originalSecret).put("room", "original-room").toString())
      val identity = "{\"certPem\":\"pinned-certificate\",\"keyPem\":\"private-key\"}"
      File(source.filesDir, "beyondbridge-tunnel/client_identity.json").apply { parentFile!!.mkdirs(); writeText(identity) }
      source.getSharedPreferences("beyondbridge_ui_prefs", 0).edit().putBoolean("dark", true).putInt("scale", 150).putStringSet("nodes", setOf("mine")).commit()
      val archive = MigrationArchive.export(source, "test-password-123".toCharArray()).readBytes()
      MigrationArchive.importArchive(target, archive, "test-password-123".toCharArray())
      val result = JSONObject(File(target.filesDir, "profiles.json").readText())
      assertEquals("private-node-key", cipher.decrypt(result.getString("token")).plaintext)
      assertNotEquals(originalSecret, result.getString("token"))
      assertEquals("original-room", result.getString("room"))
      assertEquals(identity, File(target.filesDir, "beyondbridge-tunnel/client_identity.json").readText())
      assertEquals(150, target.getSharedPreferences("beyondbridge_ui_prefs", 0).getInt("scale", 0))
      assertTrue(target.getSharedPreferences("beyondbridge_ui_prefs", 0).getBoolean("dark", false))
      assertEquals(setOf("mine"), target.getSharedPreferences("beyondbridge_ui_prefs", 0).getStringSet("nodes", emptySet()))
      val before = File(target.filesDir, "profiles.json").readBytes()
      try { MigrationArchive.importArchive(target, archive, "wrong-password-123".toCharArray()); fail("accepted bad password") }
      catch (_: javax.crypto.AEADBadTagException) { }
      assertArrayEquals(before, File(target.filesDir, "profiles.json").readBytes())
    } finally { source.close(); target.close() }
  }
}
