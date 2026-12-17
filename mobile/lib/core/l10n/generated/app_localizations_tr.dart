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
  String get moreAppearance => 'Görünüm';

  @override
  String get themeSystem => 'Sistem';

  @override
  String get themeLight => 'Açık';

  @override
  String get themeDark => 'Koyu';

  @override
  String get moreAbout => 'Hakkında';

  @override
  String get moreVersion => 'Sürüm';

  @override
  String get panelNow => 'Şimdi';

  @override
  String panelInMinutes(int minutes) {
    return '$minutes dk sonra';
  }

  @override
  String panelInHours(int hours, int minutes) {
    return '$hours sa $minutes dk sonra';
  }

  @override
  String get panelOk => 'ok';

  @override
  String get panelOkHint => 'Plana uygun yapıldı olarak işaretle';

  @override
  String get panelOkDone => 'Plana uygun yapıldı';

  @override
  String get panelUndo => 'Geri al';

  @override
  String get panelNoBlocks => 'Bugün için blok yok';

  @override
  String get panelNoBlocksHint =>
      'Planladığın zaman blokları burada sırayla görünür.';

  @override
  String get panelBlocksOver => 'Günün blokları bitti';

  @override
  String panelBlocksOk(int total, int ok) {
    return '$total bloktan $ok tanesi ok';
  }

  @override
  String panelOverdueCount(int count) {
    return '$count geciken';
  }

  @override
  String panelOverdueDays(int days) {
    return '$days gün gecikti';
  }

  @override
  String get panelToday => 'bugün';

  @override
  String panelDaysLeft(int days) {
    return '$days gün kaldı';
  }

  @override
  String get panelAreaEmpty => 'Bugün boş';

  @override
  String get panelThisWeek => 'bu hafta';

  @override
  String get panelProtein => 'protein';

  @override
  String panelWorkoutNext(String day) {
    return 'Sıradaki: $day günü';
  }

  @override
  String panelWorkoutDone(String day) {
    return 'Bugün $day günü yapıldı';
  }

  @override
  String panelSetsReps(int sets, int min, int max) {
    return '$sets×$min–$max';
  }

  @override
  String panelKg(String kg) {
    return '$kg kg';
  }

  @override
  String panelKcal(String kcal) {
    return '$kcal kcal';
  }

  @override
  String panelGrams(String grams) {
    return '$grams g';
  }

  @override
  String get panelAdviceFirst => 'ilk sefer, hafif başla';

  @override
  String get panelAdviceIncrease => 'ağırlığı artır';

  @override
  String get panelAdviceSame => 'aynı ağırlık, 1–2 tekrar daha';

  @override
  String get panelNoMeals => 'Henüz öğün yok';

  @override
  String panelMeals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count öğün',
      zero: 'Öğün yok',
    );
    return '$_temp0';
  }

  @override
  String panelOpenStack(String area) {
    return '$area kartlarını aç';
  }

  @override
  String panelCloseStack(String area) {
    return '$area kartlarını kapat';
  }

  @override
  String get panelCompleteTask => 'Görevi tamamla';

  @override
  String get panelTaskDone => 'Görev tamamlandı';

  @override
  String get panelBlockPlanned => 'Planlandı';

  @override
  String get panelBlockOther => 'Başka şey yapıldı';

  @override
  String get panelBlockSkipped => 'Atlandı';

  @override
  String get mealBreakfast => 'Kahvaltı';

  @override
  String get mealSnack => 'Ara öğün';

  @override
  String get mealLunch => 'Öğle';

  @override
  String get mealPreWorkout => 'Antrenman öncesi';

  @override
  String get mealPostWorkout => 'Antrenman sonrası';

  @override
  String get mealDinner => 'Akşam';

  @override
  String get mealNight => 'Gece';

  @override
  String get deadlineMidterm => 'Ara sınav';

  @override
  String get deadlineFinal => 'Final';

  @override
  String get deadlineQuiz => 'Quiz';

  @override
  String get deadlineAssignment => 'Ödev';

  @override
  String get deadlineProject => 'Proje';

  @override
  String get deadlinePresentation => 'Sunum';

  @override
  String get deadlineOther => 'Diğer';

  @override
  String panelEnds(String time) {
    return 'bitiş $time';
  }

  @override
  String get panelGreetMorning => 'Günaydın';

  @override
  String get panelGreetDay => 'İyi günler';

  @override
  String get panelGreetEvening => 'İyi akşamlar';

  @override
  String get panelNext => 'Sıradaki';

  @override
  String get panelAreas => 'Alanlar';

  @override
  String get panelOpen => 'açık';

  @override
  String panelDayProgress(int ok, int total) {
    return '$ok/$total ok';
  }

  @override
  String get panelDayUnit => 'gün';

  @override
  String get panelProteinLabel => 'Protein';

  @override
  String get goalsTitle => 'Hedefler';

  @override
  String get goalsPlan => 'Haftalık plan';

  @override
  String get goalsPlanOk => 'Bu hafta ok';

  @override
  String goalsPlanOf(int total) {
    return '$total bloktan';
  }

  @override
  String get goalsPlanEmpty => 'Bu hafta blok yok';

  @override
  String goalsPlanDay(String day, int total, int ok) {
    return '$day: $total bloktan $ok tanesi ok';
  }

  @override
  String get goalsGym => 'Spor';

  @override
  String goalsGymWeek(int target, int days) {
    return 'Bu hafta $target günün $days günü spor';
  }

  @override
  String goalsGymDay(String day) {
    return '$day spor yapıldı';
  }

  @override
  String get goalsWeight => 'Kilo';

  @override
  String goalsWeightChange(int days, String change) {
    return '$days günde $change kg';
  }

  @override
  String get goalsWeightFirst => 'İlk kayıt';

  @override
  String get goalsWeightNone => 'Henüz kilo kaydı yok';

  @override
  String get goalsWeightAdd => 'Kilo ekle';

  @override
  String get goalsWeightAddHint => 'Bugünkü kilonu gir';

  @override
  String get goalsWeightToday => 'Bugünkü kilo';

  @override
  String get goalsWeightInvalid => '30 ile 300 arasında bir değer gir';

  @override
  String get goalsWeightSaved => 'Kilo kaydedildi';

  @override
  String get goalsNutrition => 'Beslenme';

  @override
  String get goalsKcal => 'Kalori';

  @override
  String get goalsToday => 'Bugün';

  @override
  String get goalsProteinWeek => 'Son 7 gün protein';

  @override
  String goalsTarget(String value) {
    return 'hedef $value';
  }

  @override
  String goalsProteinDay(String day, String grams) {
    return '$day: $grams gram protein';
  }
}
