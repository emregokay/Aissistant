import { Global, Module } from "@nestjs/common";

/** Global home of runtime configuration providers. Env itself is read through `#config/env`; runtime (DB) config joins here later. */
@Global()
@Module({})
export class ConfigModule {}
