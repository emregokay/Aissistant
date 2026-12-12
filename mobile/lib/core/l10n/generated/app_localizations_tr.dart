// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTitle => 'Planlayıcı';

  @override
  String get tabToday => 'Bugün';

  @override
  String get tabWeek => 'Hafta';

  @override
  String get tabTasks => 'Görevler';

  @override
  String get tabWorkouts => 'Spor';

  @override
  String get tabMore => 'Daha fazla';

  @override
  String get loginTitle => 'Giriş yap';

  @override
  String get loginSubtitle => 'Planlayıcı hesabınla devam et.';

  @override
  String get loginUsername => 'Kullanıcı adı';

  @override
  String get loginPassword => 'Şifre';

  @override
  String get loginSubmit => 'Giriş yap';

  @override
  String get errorNetwork =>
      'İnternet bağlantısı yok. Değişikliklerin cihazda saklanıyor.';

  @override
  String get errorTimeout => 'Sunucu zamanında yanıt vermedi.';

  @override
  String get errorSessionExpired => 'Oturumun sona erdi. Tekrar giriş yap.';

  @override
  String get errorForbidden => 'Bu işlem için yetkin yok.';

  @override
  String get errorNotFound => 'Kayıt bulunamadı.';

  @override
  String get errorValidation => 'Bazı alanlar geçersiz.';

  @override
  String get errorServer => 'Sunucuda bir sorun oluştu.';

  @override
  String get errorStorage => 'Cihazdaki veriye erişilemedi.';

  @override
  String get errorUnexpected => 'Beklenmeyen bir hata oluştu.';

  @override
  String get errorInvalidCredentials => 'Kullanıcı adı ya da şifre hatalı.';

  @override
  String get errorUserLocked =>
      'Çok fazla hatalı deneme. Hesap geçici olarak kilitlendi.';

  @override
  String get errorRateLimited => 'Çok fazla istek. Biraz sonra tekrar dene.';

  @override
  String get retry => 'Tekrar dene';

  @override
  String get save => 'Kaydet';

  @override
  String get cancel => 'Vazgeç';

  @override
  String get delete => 'Sil';

  @override
  String get fieldRequired => 'Bu alan zorunlu.';

  @override
  String get fieldTooLong => 'Çok uzun.';

  @override
  String get tasksAdd => 'Görev ekle';

  @override
  String get tasksEmptyTitle => 'Henüz görev yok';

  @override
  String get tasksEmptyBody =>
      'İlk görevini ekle; internet olmasa da kaydedilir.';

  @override
  String get taskStatusTodo => 'Yapılacak';

  @override
  String get taskStatusInProgress => 'Devam ediyor';

  @override
  String get taskStatusWaiting => 'Bekliyor';

  @override
  String get taskStatusDone => 'Tamamlandı';

  @override
  String get taskPriorityHigh => 'Yüksek';

  @override
  String get taskPriorityMedium => 'Orta';

  @override
  String get taskPriorityLow => 'Düşük';

  @override
  String get taskAreaWork => 'İş';

  @override
  String get taskAreaCourse => 'Ders';

  @override
  String get taskAreaGym => 'Spor';

  @override
  String get taskAreaNutrition => 'Beslenme';

  @override
  String get taskAreaPersonal => 'Kişisel';

  @override
  String get taskAreaMeeting => 'Toplantı';

  @override
  String get taskAreaIdea => 'Fikir';

  @override
  String get taskFormNew => 'Yeni görev';

  @override
  String get taskFormEdit => 'Görevi düzenle';

  @override
  String get taskFieldTitle => 'Başlık';

  @override
  String get taskFieldArea => 'Alan';

  @override
  String get taskFieldPriority => 'Öncelik';

  @override
  String get taskFieldStatus => 'Durum';

  @override
  String get taskFieldDue => 'Bitiş tarihi';

  @override
  String get taskFieldNote => 'Not';

  @override
  String get taskNoDue => 'Yok';

  @override
  String get taskClearDue => 'Tarihi kaldır';

  @override
  String get taskDeleteConfirmTitle => 'Görev silinsin mi?';

  @override
  String get taskDeleteConfirmBody => 'Silinen görev tüm cihazlardan kalkar.';

  @override
  String get taskOverdue => 'Gecikti';

  @override
  String taskDue(String date) {
    return 'Bitiş: $date';
  }

  @override
  String taskMarkDone(String title) {
    return '$title tamamlandı olarak işaretle';
  }

  @override
  String taskMarkUndone(String title) {
    return '$title yeniden aç';
  }

  @override
  String get syncPending => 'Gönderilmeyi bekliyor';

  @override
  String get syncFailed => 'Gönderilemedi; düzenleyip tekrar kaydet';

  @override
  String get syncStateIdle => 'Güncel';

  @override
  String get syncStateRunning => 'Eşitleniyor…';

  @override
  String get syncStatePaused => 'Duraklatıldı';

  @override
  String get syncStateError => 'Eşitleme başarısız';

  @override
  String get panelOverdue => 'Geciken görevler';

  @override
  String get panelDueToday => 'Bugün biten görevler';

  @override
  String get panelOpen => 'Açık görevler';

  @override
  String get panelBlocksToday => 'Bugünkü zaman blokları';

  @override
  String get panelComingSoon => 'Panel ayrıntıları sonraki sürümde.';

  @override
  String get weekBlocks => 'Bu haftanın zaman blokları';

  @override
  String get weekGoals => 'Haftalık hedefler';

  @override
  String get weekComingSoon => 'Haftalık plan ekranı sonraki sürümde.';

  @override
  String workoutsDay(String day) {
    return 'Program $day';
  }

  @override
  String workoutsPrescription(int sets, int min, int max) {
    return '$sets set × $min–$max tekrar';
  }

  @override
  String get workoutsEmptyTitle => 'Program henüz gelmedi';

  @override
  String get workoutsEmptyBody =>
      'Eşitleme bittiğinde A/B/C programın burada görünür.';

  @override
  String get moreSync => 'Senkronizasyon';

  @override
  String get moreLastSync => 'Son eşitleme';

  @override
  String get moreNever => 'Henüz yok';

  @override
  String get morePending => 'Bekleyen değişiklik';

  @override
  String get moreFailed => 'Gönderilemeyen kayıt';

  @override
  String get moreConflicts => 'Sunucu sürümüyle değişen düzenleme';

  @override
  String get moreSyncNow => 'Şimdi eşitle';

  @override
  String get moreAccount => 'Hesap';

  @override
  String get moreSignedInDev => 'Geliştirici anahtarıyla bağlı';

  @override
  String get moreSignedIn => 'Oturum açık';

  @override
  String get moreBiometric => 'Biyometrik kilit';

  @override
  String get moreComingSoon => 'Yakında';

  @override
  String get moreSignOut => 'Çıkış yap';

  @override
  String get moreSignOutTitle => 'Çıkış yapılsın mı?';

  @override
  String get moreSignOutBody => 'Bu cihazdaki tüm veriler silinir.';

  @override
  String moreSignOutPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gönderilmemiş değişiklik kaybolacak.',
      zero: 'Bu cihazdaki tüm veriler silinir.',
    );
    return '$_temp0';
  }

  @override
  String get moreAbout => 'Hakkında';

  @override
  String get moreVersion => 'Sürüm';
}
