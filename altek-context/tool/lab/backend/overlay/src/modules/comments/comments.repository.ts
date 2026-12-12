import { Injectable } from "@nestjs/common";
import type { RequestContext } from "#core/context/request-context.js";
import { buildPagination, type DbClient } from "#db/index.js";
import type { ListCommentsQuery } from "./comments.schema.js";

export interface CreateCommentRow { resourceId: bigint; parentId: bigint | null; userId: string; content: string }
// ALL DB access; zero business rules. HARD RULE: `db: DbClient` is the FIRST parameter: callers inject the client or a `tx`.
@Injectable()
export class CommentsRepository {
  findByPublicId(db: DbClient, publicId: string, _ctx: RequestContext) { return db.comment.findFirst({ where: { publicId }, include: { user: true } }); }
  findByResource(db: DbClient, resourceId: bigint, q: ListCommentsQuery, _ctx: RequestContext) {
    return db.comment.findMany({ where: { resourceId, parentId: null }, include: { user: true }, ...buildPagination(q), orderBy: { createdAt: "desc" } });
  }
  countByResource(db: DbClient, resourceId: bigint, _ctx: RequestContext) { return db.comment.count({ where: { resourceId, parentId: null } }); }
  create(db: DbClient, data: CreateCommentRow) { return db.comment.create({ data, include: { user: true } }); }
  softDelete(db: DbClient, id: bigint) { return db.comment.update({ where: { id }, data: { deletedAt: new Date() } }); }
  incrementReplyCount(db: DbClient, id: bigint) { return db.comment.update({ where: { id }, data: { replyCount: { increment: 1 } } }); }
}
