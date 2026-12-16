package com.beyondbridge.remote.diagnostics

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DiagnosticExporterTest {
  @Test fun hidesCredentialFieldsWithoutRemovingDisconnectEvidence() {
    val input = """password="my pass" token=abcdef roomToken:xyz punchSecret=123 pairCode=456
      |{"password":"json secret", "token":"bearer token"}
      |21:33:34 DirectStreamEngine: Connection lost; codec=hevc rttMs=23.4
    """.trimMargin()
    val output = redactDiagnosticText(input)
    listOf("my pass", "abcdef", "xyz", "123", "456", "json secret", "bearer token").forEach {
      assertFalse("credential leaked: $it", output.contains(it))
    }
    assertTrue(output.contains("21:33:34 DirectStreamEngine: Connection lost; codec=hevc rttMs=23.4"))
  }

  @Test fun leavesOrdinaryDiagnosticLinesUnchanged() {
    val input = "Stream blackout detected (zeroSecs=8 tunnelConnected=true)\nfeedDecoder error: codec unavailable"
    assertEquals(input, redactDiagnosticText(input))
  }
}
