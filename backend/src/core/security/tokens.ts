import { SignJWT, decodeJwt, errors, jwtVerify, type JWTPayload } from "jose";
import { env } from "#config/env.js";
import { Errors } from "#core/errors/index.js";

// HARD RULE: jose is called here and nowhere else. `typ` keeps an access token from being replayed as a refresh token;
// `kid` lets a key rotate with a verification window.
export interface AccessClaims { sub: string; sid: string; iat: number; typ: "access" }
export interface RefreshClaims { sub: string; sid: string; fam: string; jti: string; iat: number; typ: "refresh" }
type TokenType = (AccessClaims | RefreshClaims)["typ"];

const KID = "k1";
const key = (secret: string | undefined) => new TextEncoder().encode(secret);   // env.ts refuses an api role without the secrets

const sign = (payload: JWTPayload, secret: string | undefined, ttl: string): Promise<string> =>
  new SignJWT(payload).setProtectedHeader({ alg: "HS256", kid: KID }).setIssuedAt().setExpirationTime(ttl).sign(key(secret));

export const issueAccessToken = (input: { userId: string; sessionId: string }): Promise<string> =>
  sign({ sub: input.userId, sid: input.sessionId, typ: "access" }, env.JWT_ACCESS_SECRET, env.JWT_ACCESS_TTL);

export const issueRefreshToken = (input: { userId: string; sessionId: string; familyId: string; jti: string }): Promise<string> =>
  sign({ sub: input.userId, sid: input.sessionId, fam: input.familyId, jti: input.jti, typ: "refresh" }, env.JWT_REFRESH_SECRET, env.JWT_REFRESH_TTL);

// Every failure lands on a code the client branches on.
async function verify<T>(token: string, secret: string | undefined, typ: TokenType): Promise<T> {
  try {
    const { payload } = await jwtVerify(token, key(secret), { algorithms: ["HS256"] });
    if (payload.typ === typ) return payload as T;
  } catch (error) {
    if (error instanceof errors.JWTExpired) throw Errors.unauthorized("TOKEN_EXPIRED");
  }
  throw Errors.unauthorized("TOKEN_INVALID");
}

export const verifyAccessToken = (token: string) => verify<AccessClaims>(token, env.JWT_ACCESS_SECRET, "access");
export const verifyRefreshToken = (token: string) => verify<RefreshClaims>(token, env.JWT_REFRESH_SECRET, "refresh");

/** Epoch ms of a token this process just signed: the client's refresh schedule and the session row's expiry. */
export const expiresAtOf = (token: string): number => (decodeJwt(token).exp ?? 0) * 1000;
