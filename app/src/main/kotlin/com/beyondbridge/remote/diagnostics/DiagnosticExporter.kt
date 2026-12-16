package com.beyondbridge.remote.diagnostics

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.content.FileProvider
import com.beyondbridge.remote.BuildConfig
import java.io.File
import java.io.RandomAccessFile
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import java.util.concurrent.TimeUnit
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

object DiagnosticExporter {
  // App UID logs only; no READ_LOGS, root, connection profiles, or automatic upload.
  fun createArchive(context: Context): File {
    val dir = File(context.cacheDir, "diagnostics").apply { mkdirs() }
    dir.listFiles()?.filter { it.extension == "zip" }?.sortedByDescending { it.lastModified() }
      ?.drop(3)?.forEach { it.delete() }
    val stamp = SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US).format(Date())
    val base = "BBRemote-diagnostic-$stamp-${UUID.randomUUID().toString().take(8)}"
    val raw = File(dir, "$base.tmp")
    val archive = File(dir, "$base.zip")
    try {
      val process = ProcessBuilder(
        "logcat", "-d", "-v", "threadtime", "--pid=${android.os.Process.myPid()}", "-t", "4000",
      ).redirectErrorStream(true).redirectOutput(raw).start()
      try {
        check(process.waitFor(8, TimeUnit.SECONDS)) { "日志读取超时，请稍后重试" }
        check(process.exitValue() == 0) { "系统未能读取应用日志" }
      } finally {
        process.destroy()
        if (process.isAlive) process.destroyForcibly()
      }
      val logs = RandomAccessFile(raw, "r").use { input ->
        val start = (input.length() - 2 * 1024 * 1024).coerceAtLeast(0)
        input.seek(start)
        val bytes = ByteArray((input.length() - start).toInt())
        input.readFully(bytes)
        val text = bytes.toString(Charsets.UTF_8)
        redactDiagnosticText(if (start > 0) text.substringAfter('\n', "") else text)
      }
      check(logs.isNotBlank()) { "暂未读取到日志，请先使用一次远程连接后再导出" }
      ZipOutputStream(archive.outputStream().buffered()).use { zip ->
        fun entry(name: String, content: String) {
          zip.putNextEntry(ZipEntry(name))
          zip.write(content.toByteArray(Charsets.UTF_8))
          zip.closeEntry()
        }
        entry("android.log", logs)
        entry("info.txt", """
          BB远控 Android diagnostics
          Exported: ${Date()}
          Version: ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})
          Device: ${Build.MANUFACTURER} ${Build.MODEL}
          Android: ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})
          ABI: ${Build.SUPPORTED_ABIS.joinToString()}
          Process: ${android.os.Process.myPid()}
          Scope: recent logs from this app process, up to 2 MiB.
          Configuration files, passwords and pairing databases are not attached.
        """.trimIndent())
      }
      return archive
    } catch (error: Throwable) {
      archive.delete()
      throw error
    } finally {
      raw.delete()
    }
  }

  fun share(context: Context, archive: File) {
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", archive)
    val send = Intent(Intent.ACTION_SEND).apply {
      type = "application/zip"
      putExtra(Intent.EXTRA_STREAM, uri)
      clipData = ClipData.newRawUri("BB远控诊断日志", uri)
      addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    context.startActivity(Intent.createChooser(send, "导出诊断日志"))
  }
}

internal fun redactDiagnosticText(text: String): String = credentialField.replace(text) {
  "${it.groupValues[1]}[REDACTED]"
}

private val credentialField = Regex(
  """(?i)(["']?\b(?:password|passwd|pwd|token|roomToken|punchSecret|secret|pairingCode|pairCode)\b["']?\s*[:=]\s*)("[^"\r\n]*"|'[^'\r\n]*'|[^\s,;}]+)""",
)
