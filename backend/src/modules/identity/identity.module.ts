import { Global, Module } from "@nestjs/common";
import { DETACHED_AUDIT } from "#core/errors/index.js";
import { PERMISSION_SOURCE, SESSION_RESOLVER } from "#core/security/ports.js";
import { IdentityStub } from "./identity-stub.js";

@Global()
@Module({
  providers: [IdentityStub,
    { provide: SESSION_RESOLVER, useExisting: IdentityStub },
    { provide: PERMISSION_SOURCE, useExisting: IdentityStub },
    { provide: DETACHED_AUDIT, useExisting: IdentityStub }],
  exports: [SESSION_RESOLVER, PERMISSION_SOURCE, DETACHED_AUDIT],
})
export class IdentityModule {}
