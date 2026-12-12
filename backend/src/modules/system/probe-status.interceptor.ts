import { Injectable, type CallHandler, type ExecutionContext, type NestInterceptor } from "@nestjs/common";
import type { FastifyReply } from "fastify";
import { map, type Observable } from "rxjs";

/** The one status derived from a body: `/ready` answers 503 when its payload says "unavailable". */
@Injectable()
export class ProbeStatusInterceptor implements NestInterceptor {
  intercept(context: ExecutionContext, next: CallHandler): Observable<unknown> {
    const reply = context.switchToHttp().getResponse<FastifyReply>();
    return next.handle().pipe(map((body: { data?: { status?: string } }) => {
      if (body?.data?.status === "unavailable") void reply.status(503);
      return body;
    }));
  }
}
