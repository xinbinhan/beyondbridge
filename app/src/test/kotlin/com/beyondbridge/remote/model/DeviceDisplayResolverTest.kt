package com.beyondbridge.remote.model

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DeviceDisplayResolverTest {
  @Test
  fun `Windows RDP and virtual stream adapt to rotation while physical mirror and extend retain their sizes`() {
    val rdp = ConnectionProfile(name = "Windows", host = "127.0.0.1", width = 2480, height = 2200, useVirtualDisplay = false,
      sessionProtocol = SessionProtocol.RDP)
    assertEquals(2480 to 2200, DeviceDisplayResolver.viewerDimensions(rdp, 2480, 2200))
    assertEquals(2200 to 2480, DeviceDisplayResolver.viewerDimensions(rdp, 2200, 2480))
    val stream = rdp.copy(sessionProtocol = SessionProtocol.DIRECT_STREAM, useVirtualDisplay = true)
    assertEquals(2200 to 2480, DeviceDisplayResolver.viewerDimensions(stream, 2200, 2480))
    assertEquals(2480 to 2200, DeviceDisplayResolver.viewerDimensions(stream.copy(useVirtualDisplay = false), 2200, 2480))
    assertEquals(2480 to 2200, DeviceDisplayResolver.viewerDimensions(stream, 2200, 2480, extendDisplay = true))
    assertEquals(2480 to 2200, DeviceDisplayResolver.viewerDimensions(rdp, 0, 0))
    val cover = DeviceDisplayResolver.viewerDimensions(rdp, 1080, 2520)
    assertTrue(kotlin.math.abs(cover.first.toDouble() / cover.second - 1080.0 / 2520) < 0.003)
  }

  @Test
  fun `foldable inner screen retains exact native dimensions in both orientations`() {
    assertEquals(2480 to 2200, DeviceDisplayResolver.normalizeLandscapeNativeSize(2480, 2200))
    assertEquals(2480 to 2200, DeviceDisplayResolver.normalizeStreamDimensions(2480, 2200))
    assertEquals(2200 to 2480, DeviceDisplayResolver.normalizeStreamDimensions(2200, 2480))
    val landscape = DeviceDisplayResolver.buildResolutionPresets(2480, 2200, portrait = false).first()
    val portrait = DeviceDisplayResolver.buildResolutionPresets(2480, 2200, portrait = true).first()
    assertEquals(2480 to 2200, landscape.width to landscape.height)
    assertEquals(2200 to 2480, portrait.width to portrait.height)
  }

  @Test
  fun `adaptive stream follows fold rotation and viewport without stretching or exceeding quality budget`() {
    assertEquals(2480 to 2200, DeviceDisplayResolver.fitStreamToViewport(2480, 2200, 2480, 2200))
    assertEquals(2200 to 2480, DeviceDisplayResolver.fitStreamToViewport(2480, 2200, 2200, 2480))
    assertEquals(2520 to 1080, DeviceDisplayResolver.fitStreamToViewport(2480, 2200, 2520, 1080))
    val low = DeviceDisplayResolver.fitStreamToViewport(1280, 720, 2480, 2200)
    assertTrue(low.first.toLong() * low.second <= 1280L * 720)
    assertEquals(2480.0 / 2200, low.first.toDouble() / low.second, 0.003)
    assertEquals(0, low.first % 2)
    assertEquals(0, low.second % 2)
  }

  @Test
  fun `normalizes portrait phone and tablet dimensions to landscape even pixels`() {
    assertEquals(3088 to 1440, DeviceDisplayResolver.normalizeLandscapeNativeSize(1440, 3088))
    assertEquals(2800 to 1752, DeviceDisplayResolver.normalizeLandscapeNativeSize(1752, 2800))
    assertEquals(1366 to 768, DeviceDisplayResolver.normalizeLandscapeNativeSize(1367, 769))
    assertEquals(1920 to 1080, DeviceDisplayResolver.normalizeLandscapeNativeSize(0, -1))

    val capped = DeviceDisplayResolver.normalizeLandscapeNativeSize(2160, 5040)
    assertTrue(capped.first <= 3840 && capped.second <= 2400)
    assertEquals(0, capped.first % 2)
    assertEquals(0, capped.second % 2)
  }

  @Test
  fun `builds native proportional scaled-down and standard presets for phone`() {
    val presets = DeviceDisplayResolver.buildResolutionPresets(1440, 3088)
    val sizes = presets.map { it.width to it.height }

    assertEquals(
      listOf(
        3088 to 1440,
        2316 to 1080,
        1852 to 864,
        1544 to 720,
        3840 to 2160,
        2560 to 1440,
        1920 to 1200,
        1920 to 1080,
        1280 to 720,
      ),
      sizes,
    )
    assertEquals("原生 3088×1440", presets[0].chipLabel)
    assertEquals("本机原生 (3088×1440)", presets[0].editorLabel)
    assertEquals("75% 2316×1080", presets[1].chipLabel)
    assertEquals("原生等比 75% (2316×1080)", presets[1].editorLabel)
  }

  @Test
  fun `filters sub-minimum scaled presets and deduplicates matching standard sizes`() {
    val smallPresets = DeviceDisplayResolver.buildResolutionPresets(1280, 720)
    assertTrue(smallPresets.all { it.width >= 640 && it.height >= 480 })
    assertTrue(smallPresets.any { it.width == 960 && it.height == 540 })
    assertEquals(1, smallPresets.count { it.width == 1280 && it.height == 720 })

    val fhdPresets = DeviceDisplayResolver.buildResolutionPresets(1080, 1920)
    assertEquals(1, fhdPresets.count { it.width == 1920 && it.height == 1080 })
    assertEquals("本机原生 (1920×1080)", fhdPresets.first().editorLabel)
  }

  @Test
  fun `swaps all presets and enforces oriented dimensions in portrait mode`() {
    val landscape = DeviceDisplayResolver.buildResolutionPresets(1440, 3088, portrait = false)
    val portrait = DeviceDisplayResolver.buildResolutionPresets(1440, 3088, portrait = true)

    assertEquals(landscape.size, portrait.size)
    assertEquals(landscape.map { it.height to it.width }, portrait.map { it.width to it.height })
    assertEquals("原生 1440×3088", portrait[0].chipLabel)
    assertEquals("75% 1080×2316", portrait[1].chipLabel)
    assertEquals("4K 2160×3840", portrait[4].chipLabel)
    assertEquals("2K 1440×2560", portrait[5].chipLabel)
    assertEquals("1080p 1080×1920", portrait[7].chipLabel)
    assertEquals("720p 720×1280", portrait[8].chipLabel)

    assertEquals(1440 to 2560, DeviceDisplayResolver.orientedDimensions(2560, 1440, portrait = true))
    assertEquals(1440 to 2560, DeviceDisplayResolver.orientedDimensions(1440, 2560, portrait = true))
    assertEquals(2560 to 1440, DeviceDisplayResolver.orientedDimensions(1440, 2560, portrait = false))
    assertEquals(2560 to 1440, DeviceDisplayResolver.orientedDimensions(2560, 1440, portrait = false))

    assertEquals(540 to 960, DeviceDisplayResolver.normalizeStreamDimensions(540, 960))
    assertEquals(1440 to 2560, DeviceDisplayResolver.normalizeStreamDimensions(1440, 2560))
    assertEquals(2160 to 3840, DeviceDisplayResolver.normalizeStreamDimensions(2160, 3840))
    assertEquals(2560 to 2400, DeviceDisplayResolver.normalizeStreamDimensions(2560, 2800))
  }
}
