package io.legado.reader_app

import android.content.Context
import android.content.Intent
import android.hardware.display.DisplayManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.Display
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
  private var targetRefreshRate: Float = 0f
  private var displayListenerRegistered = false
  private val displayListener = object : DisplayManager.DisplayListener {
    override fun onDisplayAdded(displayId: Int) {
      window.decorView.post { applyHighRefreshRate() }
    }

    override fun onDisplayRemoved(displayId: Int) {}

    override fun onDisplayChanged(displayId: Int) {
      window.decorView.post { applyHighRefreshRate() }
    }
  }
  private val attachedHolders = java.util.Collections.newSetFromMap(
    java.util.WeakHashMap<SurfaceHolder, Boolean>(),
  )

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      "io.legado.reader_app/external_launcher",
    ).setMethodCallHandler { call, result ->
      if (call.method != "openExternalUrl") {
        result.notImplemented()
        return@setMethodCallHandler
      }
      val rawUrl = (call.argument<String>("url") ?: "").trim()
      val uri = try {
        Uri.parse(rawUrl)
      } catch (_: Throwable) {
        null
      }
      val scheme = uri?.scheme?.lowercase()
      if (uri == null ||
        (scheme != "http" && scheme != "https") ||
        uri.host.isNullOrEmpty()
      ) {
        result.success(false)
        return@setMethodCallHandler
      }
      try {
        val intent = Intent(Intent.ACTION_VIEW, uri).apply {
          addCategory(Intent.CATEGORY_BROWSABLE)
          addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
        result.success(true)
      } catch (_: Throwable) {
        result.success(false)
      }
    }
  }

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
      window.setDecorFitsSystemWindows(false)
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
      window.isStatusBarContrastEnforced = false
      window.isNavigationBarContrastEnforced = false
    }
    @Suppress("DEPRECATION")
    window.statusBarColor = android.graphics.Color.TRANSPARENT
    @Suppress("DEPRECATION")
    window.navigationBarColor = android.graphics.Color.TRANSPARENT
    val manager = getSystemService(Context.DISPLAY_SERVICE) as? DisplayManager
    if (manager != null && !displayListenerRegistered) {
      manager.registerDisplayListener(displayListener, null)
      displayListenerRegistered = true
    }
    applyHighRefreshRate()
    window.decorView.post { applyHighRefreshRate() }
  }

  override fun onDestroy() {
    if (displayListenerRegistered) {
      val manager = getSystemService(Context.DISPLAY_SERVICE) as? DisplayManager
      manager?.unregisterDisplayListener(displayListener)
      displayListenerRegistered = false
    }
    super.onDestroy()
  }

  override fun onResume() {
    super.onResume()
    applyHighRefreshRate()
  }

  override fun onFlutterUiDisplayed() {
    super.onFlutterUiDisplayed()
    applyHighRefreshRate()
  }

  override fun onWindowFocusChanged(hasFocus: Boolean) {
    super.onWindowFocusChanged(hasFocus)
    if (hasFocus) {
      applyHighRefreshRate()
    }
  }

  private fun applyHighRefreshRate() {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
      return
    }
    val display = resolveDisplay() ?: return
    val currentMode = display.mode
    val sameResBest = display.supportedModes
      .filter {
        it.physicalWidth == currentMode.physicalWidth &&
          it.physicalHeight == currentMode.physicalHeight
      }
      .maxByOrNull { it.refreshRate }
    val bestMode = sameResBest
      ?: display.supportedModes.maxByOrNull { it.refreshRate }
      ?: currentMode

    targetRefreshRate = bestMode.refreshRate
    val attrs = window.attributes
    if (attrs.preferredDisplayModeId != bestMode.modeId ||
      attrs.preferredRefreshRate != bestMode.refreshRate
    ) {
      attrs.preferredDisplayModeId = bestMode.modeId
      attrs.preferredRefreshRate = bestMode.refreshRate
      window.attributes = attrs
    }
    applySurfaceFrameRate(window.decorView, bestMode.refreshRate)
  }

  private fun resolveDisplay(): Display? {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
      display?.let { return it }
    }
    val manager = getSystemService(Context.DISPLAY_SERVICE) as? DisplayManager
    return manager?.getDisplay(Display.DEFAULT_DISPLAY)
  }

  private fun applySurfaceFrameRate(root: View?, refreshRate: Float) {
    if (root == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.R || refreshRate <= 0f) {
      return
    }
    if (root is SurfaceView) {
      val holder = root.holder
      val surface = holder.surface
      if (surface != null && surface.isValid) {
        setSurfaceFrameRate(surface, refreshRate)
      }
      if (attachedHolders.add(holder)) {
        holder.addCallback(object : SurfaceHolder.Callback {
          override fun surfaceCreated(holder: SurfaceHolder) {
            val s = holder.surface
            if (s != null && s.isValid) {
              setSurfaceFrameRate(s, targetRefreshRate)
            }
          }

          override fun surfaceChanged(
            holder: SurfaceHolder,
            format: Int,
            width: Int,
            height: Int,
          ) {
            val s = holder.surface
            if (s != null && s.isValid) {
              setSurfaceFrameRate(s, targetRefreshRate)
            }
          }

          override fun surfaceDestroyed(holder: SurfaceHolder) {}
        })
      }
      return
    }
    if (root is ViewGroup) {
      for (i in 0 until root.childCount) {
        applySurfaceFrameRate(root.getChildAt(i), refreshRate)
      }
    }
  }

  private fun setSurfaceFrameRate(surface: Surface, refreshRate: Float) {
    if (refreshRate <= 0f || Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
      return
    }
    try {
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        surface.setFrameRate(
          refreshRate,
          Surface.FRAME_RATE_COMPATIBILITY_DEFAULT,
          Surface.CHANGE_FRAME_RATE_ALWAYS,
        )
      } else {
        @Suppress("DEPRECATION")
        surface.setFrameRate(refreshRate, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT)
      }
    } catch (_: Throwable) {
    }
  }
}
