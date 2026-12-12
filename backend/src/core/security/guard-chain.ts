import { AuthGuard } from "./auth.guard.js";
import { CsrfGuard } from "./csrf.guard.js";
import { PermissionGuard } from "./permission.guard.js";
import { RateLimitGuard } from "./rate-limit.guard.js";
import { ReauthGuard } from "./reauth.guard.js";
// The ONE place the order is written (backend/middlewares.md): registration order IS run order; every stage fails closed.
export const API_GUARD_CHAIN = [RateLimitGuard, AuthGuard, CsrfGuard] as const;
