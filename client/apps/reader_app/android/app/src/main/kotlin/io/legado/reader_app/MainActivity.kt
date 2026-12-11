package io.legado.reader_app

import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
  private var readerChannel: MethodChannel? = null
  private var interceptVolumeKeys: Boolean = false

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    val channel = MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      "io.legado.reader_app/reader_platform",
    )
    channel.setMethodCallHandler { call, result ->
      when (call.method) {
        "getAppVersion" -> {
          @Suppress("DEPRECATION")
          val info = packageManager.getPackageInfo(packageName, 0)
          result.success(info.versionName)
        }
        "setKeepScreenOn" -> {
          val enabled = (call.arguments as? Boolean) ?: false
          runOnUiThread {
            if (enabled) {
              window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
              window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
          }
          result.success(null)
        }
        "setVolumeKeyIntercept" -> {
          interceptVolumeKeys = (call.arguments as? Boolean) ?: false
          result.success(null)
        }
        else -> result.notImplemented()
      }
    }
    readerChannel = channel
  }

  override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
    if (interceptVolumeKeys) {
      when (keyCode) {
        KeyEvent.KEYCODE_VOLUME_UP -> {
          readerChannel?.invokeMethod("volumeKey", "up")
          return true
        }
        KeyEvent.KEYCODE_VOLUME_DOWN -> {
          readerChannel?.invokeMethod("volumeKey", "down")
          return true
        }
      }
    }
    return super.onKeyDown(keyCode, event)
  }

  override fun onKeyUp(keyCode: Int, event: KeyEvent?): Boolean {
    if (interceptVolumeKeys &&
        (keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
            keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)) {
      return true
    }
    return super.onKeyUp(keyCode, event)
  }
}
