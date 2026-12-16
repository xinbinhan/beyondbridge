package com.beyondbridge.remote.migration

import android.content.ClipData
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.beyondbridge.remote.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MigrationActivity : ComponentActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    setContent {
      com.beyondbridge.remote.ui.theme.BeyondBridgeRemoteTheme {
        val scope = rememberCoroutineScope()
        var password by remember { mutableStateOf("") }
        var busy by remember { mutableStateOf(false) }
        var result by remember { mutableStateOf("") }
        var imported by remember { mutableStateOf(false) }
        val legacy = BuildConfig.APPLICATION_ID == BrandStorageMigration.LEGACY_PACKAGE
        val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
          if (uri != null && com.beyondbridge.remote.rdp.RemoteSessionCoordinator.hasActiveSession.value) {
            result = "请先断开远程会话，再导入迁移文件。"
          } else if (uri != null) {
            busy = true
            scope.launch {
              try {
                withContext(Dispatchers.IO) {
                  val data = contentResolver.openInputStream(uri)!!.use { input ->
                    val output = java.io.ByteArrayOutputStream()
                    val buffer = ByteArray(8192)
                    while (true) {
                      val count = input.read(buffer); if (count < 0) break
                      require(output.size() + count <= 17 * 1024 * 1024) { "迁移文件过大" }
                      output.write(buffer, 0, count)
                    }
                    output.toByteArray()
                  }
                  MigrationArchive.importArchive(applicationContext, data, password.toCharArray())
                }
                result = "导入完成，配对证书和设置已迁移。请重新打开应用，并按系统提示授权。"
                imported = true
              } catch (_: javax.crypto.AEADBadTagException) { result = "密码不正确，或迁移文件已损坏。原有设置未改动。" }
              catch (error: Exception) { result = error.message ?: "导入失败，请保留旧应用后重试" }
              finally { busy = false; password = "" }
            }
          }
        }
        Surface(Modifier.fillMaxSize()) {
          Column(Modifier.safeDrawingPadding().padding(20.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Text("应用迁移", style = MaterialTheme.typography.headlineSmall)
            Text(if (legacy) "这是旧包名的迁移过渡版。先导出加密迁移文件，安装新包名的 BB远控 后，在同一页面导入。导入验证完成前请保留旧应用。" else "可导入旧版导出的迁移文件，保留配对证书、主机、私人节点和设置。新包名应用需要重新授予系统权限。")
            OutlinedTextField(value = password, onValueChange = { password = it }, label = { Text("迁移文件密码（至少12位）") }, visualTransformation = PasswordVisualTransformation(), singleLine = true, modifier = Modifier.fillMaxWidth(), enabled = !busy)
            Text("文件经密码加密。两边使用同一密码；请记住密码，完成后可删除迁移文件。")
            Button(enabled = !busy && password.length >= 12, onClick = {
              busy = true
              scope.launch {
                try {
                  val archive = withContext(Dispatchers.IO) { MigrationArchive.export(applicationContext, password.toCharArray()) }
                  val uri = FileProvider.getUriForFile(this@MigrationActivity, "$packageName.fileprovider", archive)
                  val share = Intent(Intent.ACTION_SEND).apply {
                    type = "application/octet-stream"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    clipData = ClipData.newRawUri("BeyondBridge迁移文件", uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                  }
                  startActivity(Intent.createChooser(share, "保存加密迁移文件"))
                  result = "导出完成。请保存文件和密码，再到新版导入；不要提前卸载旧应用。"
                } catch (error: Exception) { result = error.message ?: "导出失败" }
                finally { busy = false }
              }
            }) { Text(if (busy) "正在处理…" else "导出加密迁移文件") }
            OutlinedButton(enabled = !busy && password.length >= 12, onClick = { picker.launch(arrayOf("*/*")) }) { Text("导入迁移文件") }
            if (result.isNotBlank()) Text(result)
            if (imported) Button(onClick = { finishAffinity(); android.os.Process.killProcess(android.os.Process.myPid()) }) { Text("完成并关闭应用") }
            else TextButton(onClick = { finish() }, enabled = !busy) { Text("返回") }
          }
        }
      }
    }
  }
}
