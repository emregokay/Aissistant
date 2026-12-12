// The closed vocabulary. Clients branch on `code` (English); `message` is tr-TR screen text.
// Extend this union only together with the catalog row in standards/error-handling.md and the
// client's error map: one change, three places.
export type ErrorCode =
  | "BAD_REQUEST" | "VALIDATION_ERROR" | "IDEMPOTENCY_KEY_REQUIRED"
  | "UNAUTHORIZED" | "TOKEN_MISSING" | "TOKEN_INVALID" | "TOKEN_EXPIRED" | "SESSION_REVOKED"
  | "REFRESH_TOKEN_STALE" | "REFRESH_TOKEN_REUSED" | "INVALID_CREDENTIALS" | "TENANT_UNRESOLVED"
  | "FORBIDDEN" | "PERMISSION_DENIED" | "CSRF_TOKEN_INVALID" | "USER_INACTIVE_OR_BANNED" | "USER_LOCKED" | "TENANT_MISMATCH"
  | "REAUTH_REQUIRED" | "REAUTH_INVALID" | "REAUTH_EXPIRED" | "REAUTH_USER_MISMATCH" | "REAUTH_SCOPE_MISMATCH"
  | "STEP_UP_REQUIRED" | "MFA_REQUIRED"
  | "NOT_FOUND" | "CONFLICT" | "DUPLICATE_KEY" | "STALE_VERSION" | "IN_USE" | "IDEMPOTENCY_KEY_IN_FLIGHT"
  | "PAYLOAD_TOO_LARGE" | "FILE_TOO_LARGE" | "UNPROCESSABLE" | "INVALID_STATE_TRANSITION"
  | "IDEMPOTENCY_KEY_PAYLOAD_MISMATCH" | "NOT_RUNTIME_MUTABLE" | "WRITES_DISABLED"
  | "RATE_LIMITED" | "LOGIN_RATE_LIMITED" | "INTERNAL_ERROR" | "TENANT_CONTEXT_MISSING" | "SERVICE_UNAVAILABLE";

export const ERROR_STATUS: Readonly<Record<ErrorCode, number>> = {
  BAD_REQUEST: 400, VALIDATION_ERROR: 400, IDEMPOTENCY_KEY_REQUIRED: 400,
  UNAUTHORIZED: 401, TOKEN_MISSING: 401, TOKEN_INVALID: 401, TOKEN_EXPIRED: 401, SESSION_REVOKED: 401,
  REFRESH_TOKEN_STALE: 401, REFRESH_TOKEN_REUSED: 401, INVALID_CREDENTIALS: 401, TENANT_UNRESOLVED: 401, MFA_REQUIRED: 401,
  FORBIDDEN: 403, PERMISSION_DENIED: 403, CSRF_TOKEN_INVALID: 403, USER_INACTIVE_OR_BANNED: 403, USER_LOCKED: 403, TENANT_MISMATCH: 403,
  REAUTH_REQUIRED: 403, REAUTH_INVALID: 403, REAUTH_EXPIRED: 403, REAUTH_USER_MISMATCH: 403, REAUTH_SCOPE_MISMATCH: 403, STEP_UP_REQUIRED: 403,
  NOT_FOUND: 404, CONFLICT: 409, DUPLICATE_KEY: 409, STALE_VERSION: 409, IN_USE: 409, IDEMPOTENCY_KEY_IN_FLIGHT: 409,
  PAYLOAD_TOO_LARGE: 413, FILE_TOO_LARGE: 413, UNPROCESSABLE: 422, INVALID_STATE_TRANSITION: 422,
  IDEMPOTENCY_KEY_PAYLOAD_MISMATCH: 422, NOT_RUNTIME_MUTABLE: 422, WRITES_DISABLED: 423,
  RATE_LIMITED: 429, LOGIN_RATE_LIMITED: 429, INTERNAL_ERROR: 500, TENANT_CONTEXT_MISSING: 500, SERVICE_UNAVAILABLE: 503,
};

// Default screen text, tr-TR. One sentence per code; never a library's text.
export const ERROR_MESSAGE: Readonly<Record<ErrorCode, string>> = {
  BAD_REQUEST: "İstek okunamadı. Sayfayı yenileyip tekrar dene.", VALIDATION_ERROR: "Gönderilen veri doğrulanamadı.",
  IDEMPOTENCY_KEY_REQUIRED: "İstek anahtarı (Idempotency-Key) eksik ya da hatalı.",
  UNAUTHORIZED: "Giriş yapman gerekiyor.", TOKEN_MISSING: "Giriş yapman gerekiyor.", TOKEN_INVALID: "Oturumun geçerli değil. Tekrar giriş yap.",
  TOKEN_EXPIRED: "Oturumunun süresi doldu.", SESSION_REVOKED: "Oturumun kapatıldı. Tekrar giriş yap.",
  REFRESH_TOKEN_STALE: "Oturum yenilenemedi. Tekrar dene.", REFRESH_TOKEN_REUSED: "Oturumun güvenlik nedeniyle kapatıldı.",
  INVALID_CREDENTIALS: "Kullanıcı adı ya da şifre hatalı.", TENANT_UNRESOLVED: "Hesabın belirlenemedi.", MFA_REQUIRED: "İki adımlı doğrulama kodu gerekiyor.",
  FORBIDDEN: "Bu işlem için yetkin yok.", PERMISSION_DENIED: "Bu işlem için yetkin yok.", CSRF_TOKEN_INVALID: "Güvenlik anahtarı geçersiz. Sayfayı yenile.",
  USER_INACTIVE_OR_BANNED: "Hesabın aktif değil.", USER_LOCKED: "Çok fazla hatalı şifre. 15 dakika sonra tekrar dene ya da şifreni sıfırla.", TENANT_MISMATCH: "Bu hesap bu alana giremez.",
  REAUTH_REQUIRED: "Bu işlem için şifreni tekrar girmen gerekiyor.", REAUTH_INVALID: "Doğrulama geçerli değil.", REAUTH_EXPIRED: "Doğrulamanın süresi doldu.",
  REAUTH_USER_MISMATCH: "Doğrulama başka bir hesaba ait.", REAUTH_SCOPE_MISMATCH: "Doğrulama bu işlem için geçerli değil.", STEP_UP_REQUIRED: "Bu işlem ek doğrulama gerektiriyor.",
  NOT_FOUND: "Kayıt bulunamadı.", CONFLICT: "İşlem çakıştı. Yenileyip tekrar dene.", DUPLICATE_KEY: "Aynı anahtarla bir kayıt zaten var.",
  STALE_VERSION: "Bu kayıt başka bir yerden değiştirildi. Yenileyip tekrar dene.", IN_USE: "Kayıt kullanımda olduğu için işlem yapılamadı.",
  IDEMPOTENCY_KEY_IN_FLIGHT: "Aynı istek hâlâ işleniyor. Birazdan tekrar dene.",
  PAYLOAD_TOO_LARGE: "Gönderilen veri sınırı aşıyor.", FILE_TOO_LARGE: "Dosya boyut sınırını aşıyor.",
  UNPROCESSABLE: "İstek işlenemedi.", INVALID_STATE_TRANSITION: "Bu durum değişikliğine izin verilmiyor.",
  IDEMPOTENCY_KEY_PAYLOAD_MISMATCH: "Bu istek anahtarı farklı bir istek için kullanılmış.", NOT_RUNTIME_MUTABLE: "Bu ayar çalışırken değiştirilemez.",
  WRITES_DISABLED: "Yazma işlemleri şu anda kilitli.", RATE_LIMITED: "Çok fazla istek. Birazdan tekrar dene.", LOGIN_RATE_LIMITED: "Çok fazla giriş denemesi. Birazdan tekrar dene.",
  INTERNAL_ERROR: "Beklenmeyen bir hata oluştu.", TENANT_CONTEXT_MISSING: "Beklenmeyen bir hata oluştu.", SERVICE_UNAVAILABLE: "Bağlı olunan bir servis şu anda kullanılamıyor.",
};

// Production keeps only these `details` keys, per code (standards/error-handling.md §Body and production `details`).
export const DETAILS_EXPOSED_IN_PROD: Readonly<Partial<Record<ErrorCode, readonly string[]>>> = {
  VALIDATION_ERROR: ["formErrors", "fieldErrors"], MFA_REQUIRED: ["pendingToken", "enrolled"], STEP_UP_REQUIRED: ["level", "challenge"],
  DUPLICATE_KEY: ["fields"], IN_USE: ["count", "reason"], IDEMPOTENCY_KEY_IN_FLIGHT: ["retryAfterSeconds"], UNPROCESSABLE: ["missing"],
  RATE_LIMITED: ["retryAfterSeconds"], WRITES_DISABLED: ["lock"],
};

// Not an HttpException: the filter is the only translation point (standards/error-handling.md).
export class AppError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: ErrorCode,
    message: string,                                     // tr-TR, user-facing
    readonly details?: unknown,                          // machine tokens only
    readonly headers?: Readonly<Record<string, string>>, // e.g. Retry-After — written by the filter
    readonly isOperational = true,
  ) {
    super(message);
    this.name = "AppError";
  }
}
