package com.beyondbridge.remote

import android.app.Application
import com.beyondbridge.remote.migration.BrandStorageMigration

class BeyondBridgeApplication : Application() {
  override fun onCreate() {
    super.onCreate()
    BrandStorageMigration.prepare(this)
  }
}
