import { Controller, Get, HttpCode, Post } from "@nestjs/common";
import { Ctx } from "#core/context/ctx.decorator.js";
import type { RequestContext } from "#core/context/request-context.js";
import { success } from "#core/http/response.js";
import { Returns } from "#core/http/returns.decorator.js";
import { Idempotent } from "#core/interceptors/decorators.js";
import { Authenticated } from "#core/security/decorators.js";
import { Validated } from "#core/validation/validated.decorator.js";
import { pullResponseSchema, pushResponseSchema, syncMapper } from "./sync.mapper.js";
import { pullQuerySchema, pushBodySchema, type PullQuery, type PushInput } from "./sync.schema.js";
import { SyncService } from "./sync.service.js";

/** The mobile outbox's two routes (ai-context/contracts.md §Sync); domain CRUD goes through here only. */
@Controller("sync")
export class SyncController {
  constructor(private readonly sync: SyncService) {}

  @Get("pull") @Authenticated() @HttpCode(200) @Returns(pullResponseSchema)
  async pull(@Validated(pullQuerySchema, "query") query: PullQuery, @Ctx() ctx: RequestContext) {
    return success(syncMapper.toPull(await this.sync.pull(query, ctx)));
  }

  /** 200 with one result per mutation, in order; a refused item is a result, not an error status. */
  @Post("push") @Authenticated() @HttpCode(200) @Returns(pushResponseSchema) @Idempotent()
  async push(@Validated(pushBodySchema) body: PushInput, @Ctx() ctx: RequestContext) {
    return success(syncMapper.toPush(await this.sync.push(body, ctx)));
  }
}
