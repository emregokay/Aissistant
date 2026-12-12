import { Controller, Delete, Get, HttpCode, Post } from "@nestjs/common";
import { Ctx } from "#core/context/ctx.decorator.js";
import type { RequestContext } from "#core/context/request-context.js";
import { noContent, success } from "#core/http/response.js";
import { Returns } from "#core/http/returns.decorator.js";
import { Authenticated, Public, RateLimit } from "#core/security/decorators.js";
import { Validated } from "#core/validation/validated.decorator.js";
import { meSchema, userMapper } from "#modules/users/index.js";
import { identityMapper, sessionBundleSchema } from "./identity.mapper.js";
import { loginSchema, refreshSchema, type LoginInput, type RefreshInput } from "./identity.schema.js";
import { AuthService } from "./identity.service.js";

@Controller("auth")
export class AuthController {
  constructor(private readonly auth: AuthService) {}

  @Post("login") @Public() @RateLimit("login") @HttpCode(200) @Returns(sessionBundleSchema)
  async login(@Validated(loginSchema) body: LoginInput, @Ctx() ctx: RequestContext) {
    return success(identityMapper.toSessionBundle(await this.auth.login(body, ctx)));
  }

  @Post("refresh") @Public() @RateLimit("auth") @HttpCode(200) @Returns(sessionBundleSchema)
  async refresh(@Validated(refreshSchema) body: RefreshInput, @Ctx() ctx: RequestContext) {
    return success(identityMapper.toSessionBundle(await this.auth.refresh(body.refreshToken, ctx)));
  }
}

@Controller("sessions")
export class SessionsController {
  constructor(private readonly auth: AuthService) {}

  /** Sign out this device: revokes the session of the access token. */
  @Delete() @Authenticated() @HttpCode(204) @Returns(null)
  async signOut(@Ctx() ctx: RequestContext) {
    await this.auth.logout(ctx);
    return noContent();
  }
}

@Controller("me")
export class MeController {
  constructor(private readonly auth: AuthService) {}

  @Get() @Authenticated() @HttpCode(200) @Returns(meSchema)
  async me(@Ctx() ctx: RequestContext) {
    return success(userMapper.toMe(await this.auth.me(ctx)));
  }
}
