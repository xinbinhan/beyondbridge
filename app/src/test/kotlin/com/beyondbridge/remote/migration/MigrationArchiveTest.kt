package com.beyondbridge.remote.migration

import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class MigrationArchiveTest {
  private val password = "private-migration-passphrase".toCharArray()
  @Test fun archiveEncryptsRoundTripsAndRejectsWrongPasswordsOrTampering() {
    val content = "private certificate and pairing credentials".toByteArray()
    val encrypted = MigrationArchive.seal(content, password)
    assertFalse(encrypted.toString(Charsets.UTF_8).contains("private certificate"))
    assertArrayEquals(content, MigrationArchive.open(encrypted, password))
    for (candidate in listOf(encrypted to "incorrect-password".toCharArray(), encrypted.copyOf().apply { this[lastIndex] = (this[lastIndex].toInt() xor 1).toByte() } to password)) {
      assertThrows(javax.crypto.AEADBadTagException::class.java) { MigrationArchive.open(candidate.first, candidate.second) }
    }
  }
  @Test fun parserRejectsTraversalAndUnknownFilesBeforeImport() {
    for (path in listOf("../files/profiles.json", "files/../../outside", "/files/profiles.json", "files/unknown.json", "files/beyondbridge-tunnel/../../outside.json")) {
      val zip = ByteArrayOutputStream()
      ZipOutputStream(zip).use { z ->
        z.putNextEntry(ZipEntry("preferences.json")); z.write("{}".toByteArray()); z.closeEntry()
        z.putNextEntry(ZipEntry(path)); z.write("{}".toByteArray()); z.closeEntry()
      }
      assertThrows(IllegalArgumentException::class.java) { MigrationArchive.readEntries(zip.toByteArray()) }
    }
  }
  @Test fun parserPreservesIdentityBytesAndProfileEntries() {
    val zip = ByteArrayOutputStream()
    val entries = mapOf("preferences.json" to "{}", "files/profiles.json" to "[]", "files/beyondbridge-tunnel/client_identity.json" to "{\"certPem\":\"same-pinned-identity\"}")
    ZipOutputStream(zip).use { z -> entries.forEach { (name, value) -> z.putNextEntry(ZipEntry(name)); z.write(value.toByteArray()); z.closeEntry() } }
    val parsed = MigrationArchive.readEntries(zip.toByteArray())
    entries.forEach { (name, value) -> assertEquals(value, parsed.getValue(name).toString(Charsets.UTF_8)) }
  }
}
