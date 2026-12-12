import { Controller, Get, HttpCode, UseInterceptors } from "@nestjs/common";
import { success } from "#core/http/response.js";
import { Returns } from "#core/http/returns.decorator.js";
import { Public } from "#core/security/decorators.js";
import { ProbeStatusInterceptor } from "./probe-status.interceptor.js";
import { healthSchema, readySchema } from "./system.schema.js";
import { SystemService } from "./system.service.js";

/** Probes (operations/health-and-shutdown.md): outside the global prefix (UNPREFIXED), public, no rate budget. */
@Controller()
export class SystemController {
  constructor(private readonly system: SystemService) {}

  @Get("health") @Public() @HttpCode(200) @Returns(healthSchema)
  health() { return success({ status: "ok" as const, uptime: process.uptime() }); }   // zero dependency calls

  @Get("ready") @Public() @Returns(readySchema) @UseInterceptors(ProbeStatusInterceptor)
  async ready() { return success(await this.system.ready()); }
}
