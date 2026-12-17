import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('tr')];

  /// No description provided for @appTitle.
  ///
  /// In tr, this message translates to:
  /// **'Planlayıcı'**
  String get appTitle;

  /// No description provided for @tabToday.
  ///
  /// In tr, this message translates to:
  /// **'Bugün'**
  String get tabToday;

  /// No description provided for @tabWeek.
  ///
  /// In tr, this message translates to:
  /// **'Hafta'**
  String get tabWeek;

  /// No description provided for @tabTasks.
  ///
  /// In tr, this message translates to:
  /// **'Görevler'**
  String get tabTasks;

  /// No description provided for @tabWorkouts.
  ///
  /// In tr, this message translates to:
  /// **'Spor'**
  String get tabWorkouts;

  /// No description provided for @tabMore.
  ///
  /// In tr, this message translates to:
  /// **'Daha fazla'**
  String get tabMore;

  /// No description provided for @loginTitle.
  ///
  /// In tr, this message translates to:
  /// **'Giriş yap'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In tr, this message translates to:
  /// **'Planlayıcı hesabınla devam et.'**
  String get loginSubtitle;

  /// No description provided for @loginUsername.
  ///
  /// In tr, this message translates to:
  /// **'Kullanıcı adı'**
  String get loginUsername;

  /// No description provided for @loginPassword.
  ///
  /// In tr, this message translates to:
  /// **'Şifre'**
  String get loginPassword;

  /// No description provided for @loginSubmit.
  ///
  /// In tr, this message translates to:
  /// **'Giriş yap'**
  String get loginSubmit;

  /// No description provided for @errorNetwork.
  ///
  /// In tr, this message translates to:
  /// **'İnternet bağlantısı yok. Değişikliklerin cihazda saklanıyor.'**
  String get errorNetwork;

  /// No description provided for @errorTimeout.
  ///
  /// In tr, this message translates to:
  /// **'Sunucu zamanında yanıt vermedi.'**
  String get errorTimeout;

  /// No description provided for @errorSessionExpired.
  ///
  /// In tr, this message translates to:
  /// **'Oturumun sona erdi. Tekrar giriş yap.'**
  String get errorSessionExpired;

  /// No description provided for @errorForbidden.
  ///
  /// In tr, this message translates to:
  /// **'Bu işlem için yetkin yok.'**
  String get errorForbidden;

  /// No description provided for @errorNotFound.
  ///
  /// In tr, this message translates to:
  /// **'Kayıt bulunamadı.'**
  String get errorNotFound;

  /// No description provided for @errorValidation.
  ///
  /// In tr, this message translates to:
  /// **'Bazı alanlar geçersiz.'**
  String get errorValidation;

  /// No description provided for @errorServer.
  ///
  /// In tr, this message translates to:
  /// **'Sunucuda bir sorun oluştu.'**
  String get errorServer;

  /// No description provided for @errorStorage.
  ///
  /// In tr, this message translates to:
  /// **'Cihazdaki veriye erişilemedi.'**
  String get errorStorage;

  /// No description provided for @errorUnexpected.
  ///
  /// In tr, this message translates to:
  /// **'Beklenmeyen bir hata oluştu.'**
  String get errorUnexpected;

  /// No description provided for @errorInvalidCredentials.
  ///
  /// In tr, this message translates to:
  /// **'Kullanıcı adı ya da şifre hatalı.'**
  String get errorInvalidCredentials;

  /// No description provided for @errorUserLocked.
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla hatalı deneme. Hesap geçici olarak kilitlendi.'**
  String get errorUserLocked;

  /// No description provided for @errorRateLimited.
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla istek. Biraz sonra tekrar dene.'**
  String get errorRateLimited;

  /// No description provided for @retry.
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get retry;

  /// No description provided for @save.
  ///
  /// In tr, this message translates to:
  /// **'Kaydet'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In tr, this message translates to:
  /// **'Sil'**
  String get delete;

  /// No description provided for @fieldRequired.
  ///
  /// In tr, this message translates to:
  /// **'Bu alan zorunlu.'**
  String get fieldRequired;

  /// No description provided for @fieldTooLong.
  ///
  /// In tr, this message translates to:
  /// **'Çok uzun.'**
  String get fieldTooLong;

  /// No description provided for @tasksAdd.
  ///
  /// In tr, this message translates to:
  /// **'Görev ekle'**
  String get tasksAdd;

  /// No description provided for @tasksEmptyTitle.
  ///
  /// In tr, this message translates to:
  /// **'Henüz görev yok'**
  String get tasksEmptyTitle;

  /// No description provided for @tasksEmptyBody.
  ///
  /// In tr, this message translates to:
  /// **'İlk görevini ekle; internet olmasa da kaydedilir.'**
  String get tasksEmptyBody;

  /// No description provided for @taskStatusTodo.
  ///
  /// In tr, this message translates to:
  /// **'Yapılacak'**
  String get taskStatusTodo;

  /// No description provided for @taskStatusInProgress.
  ///
  /// In tr, this message translates to:
  /// **'Devam ediyor'**
  String get taskStatusInProgress;

  /// No description provided for @taskStatusWaiting.
  ///
  /// In tr, this message translates to:
  /// **'Bekliyor'**
  String get taskStatusWaiting;

  /// No description provided for @taskStatusDone.
  ///
  /// In tr, this message translates to:
  /// **'Tamamlandı'**
  String get taskStatusDone;

  /// No description provided for @taskPriorityHigh.
  ///
  /// In tr, this message translates to:
  /// **'Yüksek'**
  String get taskPriorityHigh;

  /// No description provided for @taskPriorityMedium.
  ///
  /// In tr, this message translates to:
  /// **'Orta'**
  String get taskPriorityMedium;

  /// No description provided for @taskPriorityLow.
  ///
  /// In tr, this message translates to:
  /// **'Düşük'**
  String get taskPriorityLow;

  /// No description provided for @taskAreaWork.
  ///
  /// In tr, this message translates to:
  /// **'İş'**
  String get taskAreaWork;

  /// No description provided for @taskAreaCourse.
  ///
  /// In tr, this message translates to:
  /// **'Ders'**
  String get taskAreaCourse;

  /// No description provided for @taskAreaGym.
  ///
  /// In tr, this message translates to:
  /// **'Spor'**
  String get taskAreaGym;

  /// No description provided for @taskAreaNutrition.
  ///
  /// In tr, this message translates to:
  /// **'Beslenme'**
  String get taskAreaNutrition;

  /// No description provided for @taskAreaPersonal.
  ///
  /// In tr, this message translates to:
  /// **'Kişisel'**
  String get taskAreaPersonal;

  /// No description provided for @taskAreaMeeting.
  ///
  /// In tr, this message translates to:
  /// **'Toplantı'**
  String get taskAreaMeeting;

  /// No description provided for @taskAreaIdea.
  ///
  /// In tr, this message translates to:
  /// **'Fikir'**
  String get taskAreaIdea;

  /// No description provided for @taskFormNew.
  ///
  /// In tr, this message translates to:
  /// **'Yeni görev'**
  String get taskFormNew;

  /// No description provided for @taskFormEdit.
  ///
  /// In tr, this message translates to:
  /// **'Görevi düzenle'**
  String get taskFormEdit;

  /// No description provided for @taskFieldTitle.
  ///
  /// In tr, this message translates to:
  /// **'Başlık'**
  String get taskFieldTitle;

  /// No description provided for @taskFieldArea.
  ///
  /// In tr, this message translates to:
  /// **'Alan'**
  String get taskFieldArea;

  /// No description provided for @taskFieldPriority.
  ///
  /// In tr, this message translates to:
  /// **'Öncelik'**
  String get taskFieldPriority;

  /// No description provided for @taskFieldStatus.
  ///
  /// In tr, this message translates to:
  /// **'Durum'**
  String get taskFieldStatus;

  /// No description provided for @taskFieldDue.
  ///
  /// In tr, this message translates to:
  /// **'Bitiş tarihi'**
  String get taskFieldDue;

  /// No description provided for @taskFieldNote.
  ///
  /// In tr, this message translates to:
  /// **'Not'**
  String get taskFieldNote;

  /// No description provided for @taskNoDue.
  ///
  /// In tr, this message translates to:
  /// **'Yok'**
  String get taskNoDue;

  /// No description provided for @taskClearDue.
  ///
  /// In tr, this message translates to:
  /// **'Tarihi kaldır'**
  String get taskClearDue;

  /// No description provided for @taskDeleteConfirmTitle.
  ///
  /// In tr, this message translates to:
  /// **'Görev silinsin mi?'**
  String get taskDeleteConfirmTitle;

  /// No description provided for @taskDeleteConfirmBody.
  ///
  /// In tr, this message translates to:
  /// **'Silinen görev tüm cihazlardan kalkar.'**
  String get taskDeleteConfirmBody;

  /// No description provided for @taskOverdue.
  ///
  /// In tr, this message translates to:
  /// **'Gecikti'**
  String get taskOverdue;

  /// No description provided for @taskDue.
  ///
  /// In tr, this message translates to:
  /// **'Bitiş: {date}'**
  String taskDue(String date);

  /// No description provided for @taskMarkDone.
  ///
  /// In tr, this message translates to:
  /// **'{title} tamamlandı olarak işaretle'**
  String taskMarkDone(String title);

  /// No description provided for @taskMarkUndone.
  ///
  /// In tr, this message translates to:
  /// **'{title} yeniden aç'**
  String taskMarkUndone(String title);

  /// No description provided for @syncPending.
  ///
  /// In tr, this message translates to:
  /// **'Gönderilmeyi bekliyor'**
  String get syncPending;

  /// No description provided for @syncFailed.
  ///
  /// In tr, this message translates to:
  /// **'Gönderilemedi; düzenleyip tekrar kaydet'**
  String get syncFailed;

  /// No description provided for @syncStateIdle.
  ///
  /// In tr, this message translates to:
  /// **'Güncel'**
  String get syncStateIdle;

  /// No description provided for @syncStateRunning.
  ///
  /// In tr, this message translates to:
  /// **'Eşitleniyor…'**
  String get syncStateRunning;

  /// No description provided for @syncStatePaused.
  ///
  /// In tr, this message translates to:
  /// **'Duraklatıldı'**
  String get syncStatePaused;

  /// No description provided for @syncStateError.
  ///
  /// In tr, this message translates to:
  /// **'Eşitleme başarısız'**
  String get syncStateError;

  /// No description provided for @weekBlocks.
  ///
  /// In tr, this message translates to:
  /// **'Bu haftanın zaman blokları'**
  String get weekBlocks;

  /// No description provided for @weekGoals.
  ///
  /// In tr, this message translates to:
  /// **'Haftalık hedefler'**
  String get weekGoals;

  /// No description provided for @weekComingSoon.
  ///
  /// In tr, this message translates to:
  /// **'Haftalık plan ekranı sonraki sürümde.'**
  String get weekComingSoon;

  /// No description provided for @workoutsDay.
  ///
  /// In tr, this message translates to:
  /// **'Program {day}'**
  String workoutsDay(String day);

  /// No description provided for @workoutsPrescription.
  ///
  /// In tr, this message translates to:
  /// **'{sets} set × {min}–{max} tekrar'**
  String workoutsPrescription(int sets, int min, int max);

  /// No description provided for @workoutsEmptyTitle.
  ///
  /// In tr, this message translates to:
  /// **'Program henüz gelmedi'**
  String get workoutsEmptyTitle;

  /// No description provided for @workoutsEmptyBody.
  ///
  /// In tr, this message translates to:
  /// **'Eşitleme bittiğinde A/B/C programın burada görünür.'**
  String get workoutsEmptyBody;

  /// No description provided for @moreSync.
  ///
  /// In tr, this message translates to:
  /// **'Senkronizasyon'**
  String get moreSync;

  /// No description provided for @moreLastSync.
  ///
  /// In tr, this message translates to:
  /// **'Son eşitleme'**
  String get moreLastSync;

  /// No description provided for @moreNever.
  ///
  /// In tr, this message translates to:
  /// **'Henüz yok'**
  String get moreNever;

  /// No description provided for @morePending.
  ///
  /// In tr, this message translates to:
  /// **'Bekleyen değişiklik'**
  String get morePending;

  /// No description provided for @moreFailed.
  ///
  /// In tr, this message translates to:
  /// **'Gönderilemeyen kayıt'**
  String get moreFailed;

  /// No description provided for @moreConflicts.
  ///
  /// In tr, this message translates to:
  /// **'Sunucu sürümüyle değişen düzenleme'**
  String get moreConflicts;

  /// No description provided for @moreSyncNow.
  ///
  /// In tr, this message translates to:
  /// **'Şimdi eşitle'**
  String get moreSyncNow;

  /// No description provided for @moreAccount.
  ///
  /// In tr, this message translates to:
  /// **'Hesap'**
  String get moreAccount;

  /// No description provided for @moreSignedInDev.
  ///
  /// In tr, this message translates to:
  /// **'Geliştirici anahtarıyla bağlı'**
  String get moreSignedInDev;

  /// No description provided for @moreSignedIn.
  ///
  /// In tr, this message translates to:
  /// **'Oturum açık'**
  String get moreSignedIn;

  /// No description provided for @moreBiometric.
  ///
  /// In tr, this message translates to:
  /// **'Biyometrik kilit'**
  String get moreBiometric;

  /// No description provided for @moreComingSoon.
  ///
  /// In tr, this message translates to:
  /// **'Yakında'**
  String get moreComingSoon;

  /// No description provided for @moreSignOut.
  ///
  /// In tr, this message translates to:
  /// **'Çıkış yap'**
  String get moreSignOut;

  /// No description provided for @moreSignOutTitle.
  ///
  /// In tr, this message translates to:
  /// **'Çıkış yapılsın mı?'**
  String get moreSignOutTitle;

  /// No description provided for @moreSignOutBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazdaki tüm veriler silinir.'**
  String get moreSignOutBody;

  /// No description provided for @moreSignOutPending.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =0{Bu cihazdaki tüm veriler silinir.} other{{count} gönderilmemiş değişiklik kaybolacak.}}'**
  String moreSignOutPending(int count);

  /// No description provided for @moreAppearance.
  ///
  /// In tr, this message translates to:
  /// **'Görünüm'**
  String get moreAppearance;

  /// No description provided for @themeSystem.
  ///
  /// In tr, this message translates to:
  /// **'Sistem'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In tr, this message translates to:
  /// **'Açık'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In tr, this message translates to:
  /// **'Koyu'**
  String get themeDark;

  /// No description provided for @moreAbout.
  ///
  /// In tr, this message translates to:
  /// **'Hakkında'**
  String get moreAbout;

  /// No description provided for @moreVersion.
  ///
  /// In tr, this message translates to:
  /// **'Sürüm'**
  String get moreVersion;

  /// No description provided for @panelNow.
  ///
  /// In tr, this message translates to:
  /// **'Şimdi'**
  String get panelNow;

  /// No description provided for @panelInMinutes.
  ///
  /// In tr, this message translates to:
  /// **'{minutes} dk sonra'**
  String panelInMinutes(int minutes);

  /// No description provided for @panelInHours.
  ///
  /// In tr, this message translates to:
  /// **'{hours} sa {minutes} dk sonra'**
  String panelInHours(int hours, int minutes);

  /// No description provided for @panelOk.
  ///
  /// In tr, this message translates to:
  /// **'ok'**
  String get panelOk;

  /// No description provided for @panelOkHint.
  ///
  /// In tr, this message translates to:
  /// **'Plana uygun yapıldı olarak işaretle'**
  String get panelOkHint;

  /// No description provided for @panelOkDone.
  ///
  /// In tr, this message translates to:
  /// **'Plana uygun yapıldı'**
  String get panelOkDone;

  /// No description provided for @panelUndo.
  ///
  /// In tr, this message translates to:
  /// **'Geri al'**
  String get panelUndo;

  /// No description provided for @panelNoBlocks.
  ///
  /// In tr, this message translates to:
  /// **'Bugün için blok yok'**
  String get panelNoBlocks;

  /// No description provided for @panelNoBlocksHint.
  ///
  /// In tr, this message translates to:
  /// **'Planladığın zaman blokları burada sırayla görünür.'**
  String get panelNoBlocksHint;

  /// No description provided for @panelBlocksOver.
  ///
  /// In tr, this message translates to:
  /// **'Günün blokları bitti'**
  String get panelBlocksOver;

  /// No description provided for @panelBlocksOk.
  ///
  /// In tr, this message translates to:
  /// **'{total} bloktan {ok} tanesi ok'**
  String panelBlocksOk(int total, int ok);

  /// No description provided for @panelOverdueCount.
  ///
  /// In tr, this message translates to:
  /// **'{count} geciken'**
  String panelOverdueCount(int count);

  /// No description provided for @panelOverdueDays.
  ///
  /// In tr, this message translates to:
  /// **'{days} gün gecikti'**
  String panelOverdueDays(int days);

  /// No description provided for @panelToday.
  ///
  /// In tr, this message translates to:
  /// **'bugün'**
  String get panelToday;

  /// No description provided for @panelDaysLeft.
  ///
  /// In tr, this message translates to:
  /// **'{days} gün kaldı'**
  String panelDaysLeft(int days);

  /// No description provided for @panelAreaEmpty.
  ///
  /// In tr, this message translates to:
  /// **'Bugün boş'**
  String get panelAreaEmpty;

  /// No description provided for @panelThisWeek.
  ///
  /// In tr, this message translates to:
  /// **'bu hafta'**
  String get panelThisWeek;

  /// No description provided for @panelProtein.
  ///
  /// In tr, this message translates to:
  /// **'protein'**
  String get panelProtein;

  /// No description provided for @panelWorkoutNext.
  ///
  /// In tr, this message translates to:
  /// **'Sıradaki: {day} günü'**
  String panelWorkoutNext(String day);

  /// No description provided for @panelWorkoutDone.
  ///
  /// In tr, this message translates to:
  /// **'Bugün {day} günü yapıldı'**
  String panelWorkoutDone(String day);

  /// No description provided for @panelSetsReps.
  ///
  /// In tr, this message translates to:
  /// **'{sets}×{min}–{max}'**
  String panelSetsReps(int sets, int min, int max);

  /// No description provided for @panelKg.
  ///
  /// In tr, this message translates to:
  /// **'{kg} kg'**
  String panelKg(String kg);

  /// No description provided for @panelKcal.
  ///
  /// In tr, this message translates to:
  /// **'{kcal} kcal'**
  String panelKcal(String kcal);

  /// No description provided for @panelGrams.
  ///
  /// In tr, this message translates to:
  /// **'{grams} g'**
  String panelGrams(String grams);

  /// No description provided for @panelAdviceFirst.
  ///
  /// In tr, this message translates to:
  /// **'ilk sefer, hafif başla'**
  String get panelAdviceFirst;

  /// No description provided for @panelAdviceIncrease.
  ///
  /// In tr, this message translates to:
  /// **'ağırlığı artır'**
  String get panelAdviceIncrease;

  /// No description provided for @panelAdviceSame.
  ///
  /// In tr, this message translates to:
  /// **'aynı ağırlık, 1–2 tekrar daha'**
  String get panelAdviceSame;

  /// No description provided for @panelNoMeals.
  ///
  /// In tr, this message translates to:
  /// **'Henüz öğün yok'**
  String get panelNoMeals;

  /// No description provided for @panelMeals.
  ///
  /// In tr, this message translates to:
  /// **'{count, plural, =0{Öğün yok} other{{count} öğün}}'**
  String panelMeals(int count);

  /// No description provided for @panelOpenStack.
  ///
  /// In tr, this message translates to:
  /// **'{area} kartlarını aç'**
  String panelOpenStack(String area);

  /// No description provided for @panelCloseStack.
  ///
  /// In tr, this message translates to:
  /// **'{area} kartlarını kapat'**
  String panelCloseStack(String area);

  /// No description provided for @panelCompleteTask.
  ///
  /// In tr, this message translates to:
  /// **'Görevi tamamla'**
  String get panelCompleteTask;

  /// No description provided for @panelTaskDone.
  ///
  /// In tr, this message translates to:
  /// **'Görev tamamlandı'**
  String get panelTaskDone;

  /// No description provided for @panelBlockPlanned.
  ///
  /// In tr, this message translates to:
  /// **'Planlandı'**
  String get panelBlockPlanned;

  /// No description provided for @panelBlockOther.
  ///
  /// In tr, this message translates to:
  /// **'Başka şey yapıldı'**
  String get panelBlockOther;

  /// No description provided for @panelBlockSkipped.
  ///
  /// In tr, this message translates to:
  /// **'Atlandı'**
  String get panelBlockSkipped;

  /// No description provided for @mealBreakfast.
  ///
  /// In tr, this message translates to:
  /// **'Kahvaltı'**
  String get mealBreakfast;

  /// No description provided for @mealSnack.
  ///
  /// In tr, this message translates to:
  /// **'Ara öğün'**
  String get mealSnack;

  /// No description provided for @mealLunch.
  ///
  /// In tr, this message translates to:
  /// **'Öğle'**
  String get mealLunch;

  /// No description provided for @mealPreWorkout.
  ///
  /// In tr, this message translates to:
  /// **'Antrenman öncesi'**
  String get mealPreWorkout;

  /// No description provided for @mealPostWorkout.
  ///
  /// In tr, this message translates to:
  /// **'Antrenman sonrası'**
  String get mealPostWorkout;

  /// No description provided for @mealDinner.
  ///
  /// In tr, this message translates to:
  /// **'Akşam'**
  String get mealDinner;

  /// No description provided for @mealNight.
  ///
  /// In tr, this message translates to:
  /// **'Gece'**
  String get mealNight;

  /// No description provided for @deadlineMidterm.
  ///
  /// In tr, this message translates to:
  /// **'Ara sınav'**
  String get deadlineMidterm;

  /// No description provided for @deadlineFinal.
  ///
  /// In tr, this message translates to:
  /// **'Final'**
  String get deadlineFinal;

  /// No description provided for @deadlineQuiz.
  ///
  /// In tr, this message translates to:
  /// **'Quiz'**
  String get deadlineQuiz;

  /// No description provided for @deadlineAssignment.
  ///
  /// In tr, this message translates to:
  /// **'Ödev'**
  String get deadlineAssignment;

  /// No description provided for @deadlineProject.
  ///
  /// In tr, this message translates to:
  /// **'Proje'**
  String get deadlineProject;

  /// No description provided for @deadlinePresentation.
  ///
  /// In tr, this message translates to:
  /// **'Sunum'**
  String get deadlinePresentation;

  /// No description provided for @deadlineOther.
  ///
  /// In tr, this message translates to:
  /// **'Diğer'**
  String get deadlineOther;

  /// No description provided for @panelEnds.
  ///
  /// In tr, this message translates to:
  /// **'bitiş {time}'**
  String panelEnds(String time);

  /// No description provided for @panelGreetMorning.
  ///
  /// In tr, this message translates to:
  /// **'Günaydın'**
  String get panelGreetMorning;

  /// No description provided for @panelGreetDay.
  ///
  /// In tr, this message translates to:
  /// **'İyi günler'**
  String get panelGreetDay;

  /// No description provided for @panelGreetEvening.
  ///
  /// In tr, this message translates to:
  /// **'İyi akşamlar'**
  String get panelGreetEvening;

  /// No description provided for @panelNext.
  ///
  /// In tr, this message translates to:
  /// **'Sıradaki'**
  String get panelNext;

  /// No description provided for @panelAreas.
  ///
  /// In tr, this message translates to:
  /// **'Alanlar'**
  String get panelAreas;

  /// No description provided for @panelOpen.
  ///
  /// In tr, this message translates to:
  /// **'açık'**
  String get panelOpen;

  /// No description provided for @panelDayProgress.
  ///
  /// In tr, this message translates to:
  /// **'{ok}/{total} ok'**
  String panelDayProgress(int ok, int total);

  /// No description provided for @panelDayUnit.
  ///
  /// In tr, this message translates to:
  /// **'gün'**
  String get panelDayUnit;

  /// No description provided for @panelProteinLabel.
  ///
  /// In tr, this message translates to:
  /// **'Protein'**
  String get panelProteinLabel;

  /// No description provided for @goalsTitle.
  ///
  /// In tr, this message translates to:
  /// **'Hedefler'**
  String get goalsTitle;

  /// No description provided for @goalsPlan.
  ///
  /// In tr, this message translates to:
  /// **'Haftalık plan'**
  String get goalsPlan;

  /// No description provided for @goalsPlanOk.
  ///
  /// In tr, this message translates to:
  /// **'Bu hafta ok'**
  String get goalsPlanOk;

  /// No description provided for @goalsPlanOf.
  ///
  /// In tr, this message translates to:
  /// **'{total} bloktan'**
  String goalsPlanOf(int total);

  /// No description provided for @goalsPlanEmpty.
  ///
  /// In tr, this message translates to:
  /// **'Bu hafta blok yok'**
  String get goalsPlanEmpty;

  /// No description provided for @goalsPlanDay.
  ///
  /// In tr, this message translates to:
  /// **'{day}: {total} bloktan {ok} tanesi ok'**
  String goalsPlanDay(String day, int total, int ok);

  /// No description provided for @goalsGym.
  ///
  /// In tr, this message translates to:
  /// **'Spor'**
  String get goalsGym;

  /// No description provided for @goalsGymWeek.
  ///
  /// In tr, this message translates to:
  /// **'Bu hafta {target} günün {days} günü spor'**
  String goalsGymWeek(int target, int days);

  /// No description provided for @goalsGymDay.
  ///
  /// In tr, this message translates to:
  /// **'{day} spor yapıldı'**
  String goalsGymDay(String day);

  /// No description provided for @goalsWeight.
  ///
  /// In tr, this message translates to:
  /// **'Kilo'**
  String get goalsWeight;

  /// No description provided for @goalsWeightChange.
  ///
  /// In tr, this message translates to:
  /// **'{days} günde {change} kg'**
  String goalsWeightChange(int days, String change);

  /// No description provided for @goalsWeightFirst.
  ///
  /// In tr, this message translates to:
  /// **'İlk kayıt'**
  String get goalsWeightFirst;

  /// No description provided for @goalsWeightNone.
  ///
  /// In tr, this message translates to:
  /// **'Henüz kilo kaydı yok'**
  String get goalsWeightNone;

  /// No description provided for @goalsWeightAdd.
  ///
  /// In tr, this message translates to:
  /// **'Kilo ekle'**
  String get goalsWeightAdd;

  /// No description provided for @goalsWeightAddHint.
  ///
  /// In tr, this message translates to:
  /// **'Bugünkü kilonu gir'**
  String get goalsWeightAddHint;

  /// No description provided for @goalsWeightToday.
  ///
  /// In tr, this message translates to:
  /// **'Bugünkü kilo'**
  String get goalsWeightToday;

  /// No description provided for @goalsWeightInvalid.
  ///
  /// In tr, this message translates to:
  /// **'30 ile 300 arasında bir değer gir'**
  String get goalsWeightInvalid;

  /// No description provided for @goalsWeightSaved.
  ///
  /// In tr, this message translates to:
  /// **'Kilo kaydedildi'**
  String get goalsWeightSaved;

  /// No description provided for @goalsNutrition.
  ///
  /// In tr, this message translates to:
  /// **'Beslenme'**
  String get goalsNutrition;

  /// No description provided for @goalsKcal.
  ///
  /// In tr, this message translates to:
  /// **'Kalori'**
  String get goalsKcal;

  /// No description provided for @goalsToday.
  ///
  /// In tr, this message translates to:
  /// **'Bugün'**
  String get goalsToday;

  /// No description provided for @goalsProteinWeek.
  ///
  /// In tr, this message translates to:
  /// **'Son 7 gün protein'**
  String get goalsProteinWeek;

  /// No description provided for @goalsTarget.
  ///
  /// In tr, this message translates to:
  /// **'hedef {value}'**
  String goalsTarget(String value);

  /// No description provided for @goalsProteinDay.
  ///
  /// In tr, this message translates to:
  /// **'{day}: {grams} gram protein'**
  String goalsProteinDay(String day, String grams);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'tr':
      return AppLocalizationsTr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
