import { Injectable } from "@nestjs/common";
import type { DbClient } from "#db/index.js";
@Injectable()
export class OutboxService {
  async enqueue(topic: string, payload: Record<string, string>, tx: DbClient): Promise<void> {
    await tx.outboxEvent.create({ data: { topic, payload } });
  }
}
