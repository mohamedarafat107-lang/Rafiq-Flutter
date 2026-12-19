import 'package:flutter/services.dart';

/// صوت حبة المسبحة — أصلي خفيف، بلا مكتبة جديدة.
///
/// لماذا لا `SystemSound`؟ نقرة النظام على سامسونج لا تُسمع عادة إن
/// كانت أصوات اللمس مقفولة، فبدا للمستخدم أن لا صوت أصلاً. البديل
/// ملفا WAV صغيران في موارد أندرويد (`res/raw`) يشغّلهما `SoundPool`
/// في `MainActivity` عبر هذه القناة: لا مكتبة، لا إذن، لا خدمة خلفية.
///
/// الصوتان مولّدان برمجياً لرفيق من الصفر (نقرة حبة خشبية: ضجيج
/// قصير مرشّح + رنين مخمّد؛ والهدف حبتان هادئتان) — ليسا تسجيلاً
/// لأحد ولا مقتبسين، فلا حقوق عليهما. مجموعهما أقل من 23KB.
///
/// الاحترام: لا يُستدعى أصلاً إلا إن فعّل المستخدم «صوت عند العدّ»
/// (مقفول افتراضياً)، والجانب الأصلي يرفض التشغيل في وضع الصامت
/// والاهتزاز. أي فشل قناة (منصة أخرى/اختبار) صمت آمن لا يعطّل العدّ.
class BeadSound {
  BeadSound._();

  static const MethodChannel channel =
      MethodChannel('com.arafat.rafiq/bead_sound');

  static Future<void> playBead() => _play('playBead');

  static Future<void> playGoal() => _play('playGoal');

  static Future<void> _play(String method) async {
    try {
      await channel.invokeMethod<bool>(method);
    } on MissingPluginException {
      // لا جانب أصلي هنا (اختبار/منصة أخرى): العدّ يعمل بلا صوت.
    } on PlatformException {
      // فشل صوت لا يعطّل عبادة ولا عدّاداً.
    }
  }
}
