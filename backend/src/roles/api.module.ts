import { Module } from "@nestjs/common";
import { APP_FILTER, APP_GUARD, APP_INTERCEPTOR } from "@nestjs/core";
import { ConfigModule } from "#config/config.module.js";
import { GlobalExceptionFilter } from "#core/errors/index.js";
import { AuditInterceptor } from "#core/interceptors/audit.interceptor.js";
import { IdempotencyInterceptor } from "#core/interceptors/idempotency.interceptor.js";
import { API_GUARD_CHAIN } from "#core/security/guard-chain.js";
import { DbModule } from "#db/index.js";
import { IdentityModule } from "#modules/identity/index.js";
import { SyncModule } from "#modules/sync/index.js";
import { SystemModule } from "#modules/system/system.module.js";

@Module({
  imports: [DbModule, ConfigModule, IdentityModule, SyncModule, SystemModule],
  providers: [
    { provide: APP_FILTER, useClass: GlobalExceptionFilter },
    ...API_GUARD_CHAIN.map((useClass) => ({ provide: APP_GUARD, useClass })),
    { provide: APP_INTERCEPTOR, useClass: IdempotencyInterceptor },
    { provide: APP_INTERCEPTOR, useClass: AuditInterceptor },
  ],
})
export class ApiModule {}
