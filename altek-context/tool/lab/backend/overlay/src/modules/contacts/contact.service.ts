import { Injectable } from "@nestjs/common";
import type { RequestContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import type { DbClient } from "#db/index.js";
@Injectable()
export class ContactService {
  async requireInReach(db: DbClient, publicId: string, _ctx: RequestContext) {
    const row = await db.contact.findFirst({ where: { publicId } });
    if (!row) throw Errors.notFound("Contact");
    return row;
  }
}
