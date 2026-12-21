import re, pathlib
a = pathlib.Path('android/app')
# Manifest
m = a / 'src/main/AndroidManifest.xml'
s = m.read_text()
perms = ''.join(f'    <uses-permission android:name="android.permission.{p}"/>\n' for p in
    ['INTERNET', 'POST_NOTIFICATIONS', 'RECEIVE_BOOT_COMPLETED', 'WAKE_LOCK'])
s = s.replace('<application', perms + '    <application', 1)
s = re.sub(r'android:label="[^"]*"', 'android:label="EmreTV"', s, 1)
s = s.replace('<application', '<application android:usesCleartextTraffic="true"', 1)
s = s.replace('<activity', '<activity android:windowLayoutInDisplayCutoutMode="shortEdges"', 1)
m.write_text(s)
# Gradle
g = a / 'build.gradle'
kts = False
if not g.exists():
    g = a / 'build.gradle.kts'; kts = True
s = g.read_text()
if kts:
    s = re.sub(r'(?m)^[ \t]*minSdk(Version)?\b.*$', '        minSdk = 24', s, 1)
    s = s.replace('compileOptions {', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true', 1)
    s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")\n}\n'
else:
    s = re.sub(r'(?m)^[ \t]*minSdk(Version)?\b.*$', '        minSdkVersion 24', s, 1)
    s = s.replace('compileOptions {', 'compileOptions {\n        coreLibraryDesugaringEnabled true', 1)
    s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.0.4'\n}\n"
g.write_text(s)

pg = a / "proguard-rules.pro"
pg_rules = """-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
"""
if pg.exists():
    cur = pg.read_text()
    for line in pg_rules.strip().splitlines():
        if line not in cur:
            cur += "\n" + line + "\n"
    pg.write_text(cur)
else:
    pg.write_text(pg_rules)

if "proguard-rules.pro" not in s:
    if "proguard-android-optimize.txt" in s:
        s = s.replace(
            'getDefaultProguardFile("proguard-android-optimize.txt")',
            'getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro"',
        ).replace(
            "getDefaultProguardFile('proguard-android-optimize.txt')",
            "getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'",
        )
    else:
        extra = '\nandroid { buildTypes { release { proguardFiles getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro" } } }\n'
        s += extra
    g.write_text(s)

print('patched', g)
import glob
for f in glob.glob('android/app/src/main/res/values*/styles.xml'):
    t=pathlib.Path(f);x=t.read_text()
    x=re.sub(r'(<style name="(?:Launch|Normal)Theme"[^>]*>)',r'\1<item name="android:windowLayoutInDisplayCutoutMode">shortEdges</item>',x)
    t.write_text(x)
import shutil
k=pathlib.Path('tools/debug.keystore')
if k.exists():
    d=pathlib.Path.home()/'.android';d.mkdir(exist_ok=True);shutil.copy(k,d/'debug.keystore')
pp=pathlib.Path('pubspec.yaml');t=pp.read_text()
pp.write_text(re.sub(r'(?m)^version:.*$','version: 6.3.0+'+str(2000+int(__import__('os').environ.get('GITHUB_RUN_NUMBER','0'))),t))
import os
if os.environ.get('TV')=='1':
    m=a/'src/main/AndroidManifest.xml';s=m.read_text()
    f='<uses-feature android:name="android.hardware.touchscreen" android:required="false"/><uses-feature android:name="android.software.leanback" android:required="false"/>'
    s=s.replace('<application',f+'<application android:banner="@drawable/tv_banner"',1)
    c='android.intent.category.LAUNCHER"/>'
    s=s.replace(c,c+'<category android:name="android.intent.category.LEANBACK_LAUNCHER"/>',1)
    m.write_text(s)
    g2=g.read_text()
    r='applicationId = "com.emre.emretv.tv"' if kts else 'applicationId "com.emre.emretv.tv"'
    g2=re.sub(r'applicationId\s*=?\s*"[^"]*"',r,g2,1)
    g.write_text(g2)
    print('TV id:',g)
    # EXO_YAMA: TV icin yerel ExoPlayer (Media3) eklentisi
    ex = pathlib.Path('tools/exo')
    if ex.exists():
        gs = g.read_text()
        v = '1.4.1'
        if kts:
            gs += '\ndependencies {\n    implementation("androidx.media3:media3-exoplayer:%s")\n    implementation("androidx.media3:media3-exoplayer-hls:%s")\n}\n' % (v, v)
        else:
            gs += "\ndependencies {\n    implementation 'androidx.media3:media3-exoplayer:%s'\n    implementation 'androidx.media3:media3-exoplayer-hls:%s'\n}\n" % (v, v)
        g.write_text(gs)
        for k in a.rglob('MainActivity.*'):
            if k.suffix == '.kt':
                pk = re.search(r'package\s+([\w.]+)', k.read_text())
                if pk:
                    (k.parent / 'ExoPlugin.kt').write_text((ex / 'ExoPlugin.kt').read_text().replace('PKG', pk.group(1)))
                    k.write_text((ex / 'MainActivityTv.kt').read_text().replace('PKG', pk.group(1)))
                    print('EXO plugin ok', k)

# SABIT_IMZA: release imzasini tools/debug.keystore'a sabitle
import pathlib as _pl
for _n, _kts in (('build.gradle', 0), ('build.gradle.kts', 1)):
    _p = _pl.Path('android/app') / _n
    if _p.exists():
        _s = _p.read_text()
        if 'tools/debug.keystore' not in _s:
            _b = ('signingConfigs { getByName("debug") { storeFile = file("../../tools/debug.keystore"); storePassword = "android"; keyAlias = "androiddebugkey"; keyPassword = "android" } }\n    ' if _kts else
                  "signingConfigs { debug { storeFile file('../../tools/debug.keystore'); storePassword 'android'; keyAlias 'androiddebugkey'; keyPassword 'android' } }\n    ")
            _s = _s.replace('buildTypes', _b + 'buildTypes', 1)
            _p.write_text(_s)
            print('SABIT_IMZA ok', _n)
KT_SRC = 'package PKG\n\nimport android.annotation.SuppressLint\nimport android.content.res.Configuration\nimport android.app.PictureInPictureParams\nimport android.os.Build\nimport android.util.Rational\nimport io.flutter.embedding.android.FlutterActivity\nimport io.flutter.embedding.engine.FlutterEngine\nimport io.flutter.plugin.common.MethodChannel\n\n@SuppressLint("NewApi", "Override")\nclass MainActivity : FlutterActivity() {\n    private var pipOk = false\n    private var ch: MethodChannel? = null\n\n    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {\n        super.configureFlutterEngine(flutterEngine)\n        val c = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "emretv/pip")\n        ch = c\n        c.setMethodCallHandler { call, result ->\n            when (call.method) {\n                "arm" -> {\n                    pipOk = (call.arguments as? Boolean) ?: false\n                    result.success(null)\n                }\n                "enter" -> {\n                    enterPip()\n                    result.success(null)\n                }\n                else -> result.notImplemented()\n            }\n        }\n    }\n\n    private fun enterPip() {\n        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {\n            try {\n                val p = PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build()\n                enterPictureInPictureMode(p)\n            } catch (e: Exception) {\n            }\n        }\n    }\n\n    override fun onUserLeaveHint() {\n        super.onUserLeaveHint()\n        if (pipOk) enterPip()\n    }\n\n    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {\n        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)\n        ch?.invokeMethod("pip", isInPictureInPictureMode)\n    }\n}\n'

KT_EXO_PIP_SRC = 'package PKG\n\nimport android.annotation.SuppressLint\nimport android.app.PictureInPictureParams\nimport android.content.Context\nimport android.content.res.Configuration\nimport android.media.AudioManager\nimport android.os.Build\nimport android.os.Handler\nimport android.os.Looper\nimport android.os.PowerManager\nimport android.provider.Settings\nimport android.util.Rational\nimport android.view.WindowManager\nimport androidx.lifecycle.Lifecycle\nimport kotlin.math.roundToInt\nimport io.flutter.embedding.android.FlutterActivity\nimport io.flutter.embedding.engine.FlutterEngine\nimport io.flutter.plugin.common.MethodChannel\n\n@SuppressLint("NewApi", "Override")\nclass MainActivity : FlutterActivity() {\n    private var pipOk = false\n    private var wasInPip = false\n    private var pipExitPending = false\n    private var closingFromPip = false\n    private var ch: MethodChannel? = null\n    private val mainHandler = Handler(Looper.getMainLooper())\n    private var pipCloseTask: Runnable? = null\n    private var pipExitExpireTask: Runnable? = null\n\n    private fun isScreenInteractive(): Boolean {\n        return try {\n            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager\n            pm?.isInteractive ?: true\n        } catch (_: Exception) {\n            true\n        }\n    }\n\n    private fun cancelPipClose() {\n        pipCloseTask?.let { mainHandler.removeCallbacks(it) }\n        pipCloseTask = null\n        closingFromPip = false\n    }\n\n    private fun clearPipExitFlag() {\n        pipExitExpireTask?.let { mainHandler.removeCallbacks(it) }\n        pipExitExpireTask = null\n        pipExitPending = false\n    }\n\n    private fun schedulePipClose() {\n        if (closingFromPip || isFinishing || isDestroyed) return\n        closingFromPip = true\n        wasInPip = false\n        clearPipExitFlag()\n        ExoPlugin.pauseAll()\n        try {\n            ch?.invokeMethod("pip_close", null)\n        } catch (_: Exception) {\n        }\n        val r = Runnable {\n            pipCloseTask = null\n            if (closingFromPip && !isFinishing && !isDestroyed) {\n                if (Build.VERSION.SDK_INT >= 21) {\n                    finishAndRemoveTask()\n                } else {\n                    finish()\n                }\n            }\n        }\n        pipCloseTask = r\n        mainHandler.postDelayed(r, 220L)\n    }\n\n    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {\n        super.configureFlutterEngine(flutterEngine)\n        ExoPlugin.register(flutterEngine, applicationContext, this)\n        val c = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "emretv/pip")\n        ch = c\n        c.setMethodCallHandler { call, result ->\n            when (call.method) {\n                "arm" -> {\n                    pipOk = (call.arguments as? Boolean) ?: false\n                    result.success(null)\n                }\n                "enter" -> {\n                    enterPip()\n                    result.success(null)\n                }\n                else -> result.notImplemented()\n            }\n        }\n        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "emretv/sys")\n            .setMethodCallHandler { call, result ->\n                when (call.method) {\n                    "getVol" -> {\n                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager\n                        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)\n                        val cur = am.getStreamVolume(AudioManager.STREAM_MUSIC)\n                        result.success(cur.toDouble() / max.toDouble())\n                    }\n                    "setVol" -> {\n                        val v = ((call.arguments as? Number)?.toDouble() ?: 0.5).coerceIn(0.0, 1.0)\n                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager\n                        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)\n                        am.setStreamVolume(\n                            AudioManager.STREAM_MUSIC,\n                            (v * max).roundToInt().coerceIn(0, max),\n                            0\n                        )\n                        result.success(null)\n                    }\n                    "getBri" -> {\n                        val cur = window.attributes.screenBrightness\n                        if (cur >= 0f) {\n                            result.success(cur.toDouble().coerceIn(0.0, 1.0))\n                        } else {\n                            val sys = try {\n                                Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS)\n                            } catch (_: Exception) {\n                                128\n                            }\n                            result.success((sys / 255.0).coerceIn(0.0, 1.0))\n                        }\n                    }\n                    "setBri" -> {\n                        val v = (call.arguments as? Number)?.toDouble() ?: -1.0\n                        runOnUiThread {\n                            val lp = window.attributes\n                            lp.screenBrightness = if (v < 0.0) {\n                                WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE\n                            } else {\n                                v.toFloat().coerceIn(0.01f, 1.0f)\n                            }\n                            window.attributes = lp\n                        }\n                        result.success(null)\n                    }\n                    "setKeepOn" -> {\n                        val on = (call.arguments as? Boolean) ?: false\n                        runOnUiThread {\n                            if (on) {\n                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)\n                            } else {\n                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)\n                            }\n                        }\n                        result.success(null)\n                    }\n                    else -> result.notImplemented()\n                }\n            }\n    }\n\n    override fun onStart() {\n        ExoPlugin.onForeground()\n        super.onStart()\n    }\n\n    override fun onResume() {\n        super.onResume()\n        cancelPipClose()\n        clearPipExitFlag()\n        if (Build.VERSION.SDK_INT < 24 || !isInPictureInPictureMode) {\n            wasInPip = false\n        }\n    }\n\n    override fun onStop() {\n        val stillInPip = Build.VERSION.SDK_INT >= 24 && isInPictureInPictureMode\n        if (!stillInPip) {\n            ExoPlugin.pauseAll()\n            if ((wasInPip || pipExitPending) && !isChangingConfigurations && isScreenInteractive()) {\n                schedulePipClose()\n            }\n        }\n        super.onStop()\n    }\n\n    override fun onDestroy() {\n        cancelPipClose()\n        clearPipExitFlag()\n        if (!isChangingConfigurations) {\n            ExoPlugin.releaseFor(this)\n        }\n        super.onDestroy()\n    }\n\n    private fun enterPip() {\n        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {\n            try {\n                val p = PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build()\n                enterPictureInPictureMode(p)\n            } catch (_: Exception) {\n            }\n        }\n    }\n\n    override fun onUserLeaveHint() {\n        super.onUserLeaveHint()\n        if (pipOk) enterPip()\n    }\n\n    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {\n        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)\n        if (isInPictureInPictureMode) {\n            cancelPipClose()\n            clearPipExitFlag()\n            wasInPip = true\n            ch?.invokeMethod("pip", true)\n        } else {\n            ch?.invokeMethod("pip", false)\n            if (wasInPip && !isChangingConfigurations && isScreenInteractive()) {\n                if (lifecycle.currentState == Lifecycle.State.CREATED) {\n                    schedulePipClose()\n                } else {\n                    clearPipExitFlag()\n                    pipExitPending = true\n                    val exp = Runnable {\n                        pipExitExpireTask = null\n                        pipExitPending = false\n                    }\n                    pipExitExpireTask = exp\n                    mainHandler.postDelayed(exp, 1500L)\n                }\n            }\n        }\n    }\n}\n'

# PIP_YAMA: mobil build icin kucuk pencere (PiP) + yerel ExoPlayer (Media3)
import re as _re, pathlib as _pl2, os as _os2
if _os2.environ.get('TV') != '1':
    _m = _pl2.Path('android/app/src/main/AndroidManifest.xml')
    if _m.exists():
        _t = _m.read_text()
        if 'supportsPictureInPicture' not in _t:
            _t = _re.sub(r'<activity\s', '<activity android:supportsPictureInPicture="true" android:resizeableActivity="true" ', _t, count=1)
            _m.write_text(_t)
            print('PIP manifest ok')
    _ex = _pl2.Path('tools/exo')
    if _ex.exists():
        _gs = g.read_text()
        if 'media3-exoplayer:' not in _gs:
            _v = '1.4.1'
            if kts:
                _gs += '\ndependencies {\n    implementation("androidx.media3:media3-exoplayer:%s")\n    implementation("androidx.media3:media3-exoplayer-hls:%s")\n}\n' % (_v, _v)
            else:
                _gs += "\ndependencies {\n    implementation 'androidx.media3:media3-exoplayer:%s'\n    implementation 'androidx.media3:media3-exoplayer-hls:%s'\n}\n" % (_v, _v)
            g.write_text(_gs)
            print('EXO mobil deps ok', g)
    _ks = list(_pl2.Path('android/app/src/main').rglob('MainActivity.*'))
    for _k in _ks:
        if _k.suffix == '.kt':
            _pk = _re.search(r'package\s+([\w.]+)', _k.read_text())
            if _pk:
                if _ex.exists():
                    (_k.parent / 'ExoPlugin.kt').write_text((_ex / 'ExoPlugin.kt').read_text().replace('PKG', _pk.group(1)))
                    _k.write_text(KT_EXO_PIP_SRC.replace('PKG', _pk.group(1)))
                    print('EXO+PIP MainActivity ok', _k)
                else:
                    _k.write_text(KT_SRC.replace('PKG', _pk.group(1)))
                    print('PIP MainActivity ok', _k)
