import { Global, Module } from "@nestjs/common";
import { APP_FILTER, APP_GUARD, APP_INTERCEPTOR } from "@nestjs/core";
import { ConfigModule } from "#config/config.module.js";
import { DETACHED_AUDIT, GlobalExceptionFilter } from "#core/errors/index.js";
import { AuditInterceptor } from "#core/interceptors/audit.interceptor.js";
import { IdempotencyInterceptor } from "#core/interceptors/idempotency.interceptor.js";
import { API_GUARD_CHAIN } from "#core/security/guard-chain.js";
import { PERMISSION_SOURCE, SESSION_RESOLVER } from "#core/security/ports.js";
import { DbModule } from "#db/index.js";
import { CommentsModule } from "#modules/comments/comments.module.js";
import { LabIdentity } from "../lab/lab-identity.js";
import { LabModule } from "../lab/lab.controller.js";

@Global()
@Module({
  providers: [LabIdentity,
    { provide: SESSION_RESOLVER, useExisting: LabIdentity },
    { provide: PERMISSION_SOURCE, useExisting: LabIdentity },
    { provide: DETACHED_AUDIT, useExisting: LabIdentity }],
  exports: [SESSION_RESOLVER, PERMISSION_SOURCE, DETACHED_AUDIT, LabIdentity],
})
class LabKernelModule {}

@Module({
  // LAB_CONTRACT_CLEAN: the feature alone, to prove the entry serves when the contract holds (the lab's own routes break it on purpose).
  imports: [DbModule, ConfigModule, LabKernelModule, CommentsModule, ...(process.env.LAB_CONTRACT_CLEAN ? [] : [LabModule])],
  providers: [
    { provide: APP_FILTER, useClass: GlobalExceptionFilter },
    ...API_GUARD_CHAIN.map((useClass) => ({ provide: APP_GUARD, useClass })),
    { provide: APP_INTERCEPTOR, useClass: IdempotencyInterceptor },
    { provide: APP_INTERCEPTOR, useClass: AuditInterceptor },
  ],
})
export class ApiModule {}
