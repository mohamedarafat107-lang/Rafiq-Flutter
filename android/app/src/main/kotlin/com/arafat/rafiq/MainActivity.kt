package com.arafat.rafiq

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// النشاط الرئيسي، ومعه قناة صوت حبة المسبحة وحدها.
///
/// `SoundPool` أندرويد مدمج يشغّل ملفين صغيرين من `res/raw` مولّدين
/// لرفيق (انظر lib/core/audio/bead_sound.dart): لا مكتبة ولا إذن ولا
/// خدمة خلفية، والصوت لحظي عند نقرة المستخدم نفسه داخل التطبيق.
/// وضع الصامت والاهتزاز يُحترمان هنا صراحة، فلا صوت فيهما ولو كان
/// إعداد السبحة مفعّلاً. لا علاقة لهذه القناة بالأذان أو الإشعارات.
class MainActivity : FlutterActivity() {

    private var soundPool: SoundPool? = null
    private var beadId = 0
    private var goalId = 0
    private val loaded = mutableSetOf<Int>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val pool = SoundPool.Builder()
            .setMaxStreams(4)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    // وسائط لا صوت نظام: نقرة النظام صامتة عملياً على
                    // سامسونج إن أُقفلت أصوات اللمس، والمستخدم هنا
                    // ينقر بنفسه داخل التطبيق وقد فعّل الصوت اختياراً.
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            .build()
        pool.setOnLoadCompleteListener { _, sampleId, status ->
            if (status == 0) loaded.add(sampleId)
        }
        beadId = pool.load(this, R.raw.tasbeeh_bead, 1)
        goalId = pool.load(this, R.raw.tasbeeh_goal, 1)
        soundPool = pool

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.arafat.rafiq/bead_sound"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "playBead" -> result.success(play(beadId))
                "playGoal" -> result.success(play(goalId))
                else -> result.notImplemented()
            }
        }
    }

    private fun play(sampleId: Int): Boolean {
        val audio = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return false
        // الصامت والاهتزاز حدّ لا يُتجاوز، أياً كان إعداد السبحة.
        if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) return false
        if (sampleId == 0 || sampleId !in loaded) return false
        return (soundPool?.play(sampleId, 1f, 1f, 1, 0, 1f) ?: 0) != 0
    }

    override fun onDestroy() {
        soundPool?.release()
        soundPool = null
        super.onDestroy()
    }
}
