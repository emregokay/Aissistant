import { SetMetadata } from "@nestjs/common";
import type { PermKey } from "#constants/permissions.js";

export const IS_PUBLIC = Symbol("app:public");
export const AUTHENTICATED = Symbol("app:authenticated");
export const REQUIRE_PERMISSION = Symbol("app:require-permission");
export const RATE_LIMIT = Symbol("app:rate-limit");
export const REQUIRE_REAUTH = Symbol("app:require-reauth");
// Every route carries exactly ONE of the first three; a route with none fails at boot (check:endpoint-coverage).
/** No credential: sign-in, refresh, one-time-token flows, inbound webhooks, public lead intake. */
export const Public = () => SetMetadata(IS_PUBLIC, true);
/** A credential, no key: the self-service list (backend/routing-and-validation.md). */
export const Authenticated = () => SetMetadata(AUTHENTICATED, true);
/** One key from the catalog, never a string literal. */
export const RequirePermission = (key: PermKey) => SetMetadata(REQUIRE_PERMISSION, key);
/** A named budget (security/rate-limit.md). A @Public() route under the prefix without one fails at boot. */
export const RateLimit = (budget: string, options?: Record<string, unknown>) => SetMetadata(RATE_LIMIT, { budget, ...options });
/** Step-up on a DANGEROUS_PERMS route (security/audit-and-reauth.md). */
export const RequireReauth = (scope?: string) => SetMetadata(REQUIRE_REAUTH, { scope });
