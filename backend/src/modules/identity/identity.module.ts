import { Global, Module } from "@nestjs/common";
import { DETACHED_AUDIT } from "#core/errors/index.js";
import { PERMISSION_SOURCE, SESSION_RESOLVER } from "#core/security/ports.js";
import { AuthorizationService } from "./authorization.service.js";
import { AuthController, MeController, SessionsController } from "./identity.controller.js";
import { IdentityRepository } from "./identity.repository.js";
import { AuthService } from "./identity.service.js";
import { SecurityEventsService } from "./security-events.service.js";
import { SessionService } from "./session.service.js";

/** Binds the three kernel ports the guards and the exception filter inject (security/auth.md). */
@Global()
@Module({
  controllers: [AuthController, SessionsController, MeController],
  providers: [IdentityRepository, AuthService, SessionService, AuthorizationService, SecurityEventsService,
    { provide: SESSION_RESOLVER, useExisting: SessionService },
    { provide: PERMISSION_SOURCE, useExisting: AuthorizationService },
    { provide: DETACHED_AUDIT, useExisting: SecurityEventsService }],
  exports: [SESSION_RESOLVER, PERMISSION_SOURCE, DETACHED_AUDIT],
})
export class IdentityModule {}
