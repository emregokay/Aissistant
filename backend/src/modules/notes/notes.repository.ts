import { Injectable } from "@nestjs/common";
import { syncableTable } from "#db/index.js";

/** ALL notes table access: one syncable table per model (database/data-access.md). */
@Injectable()
export class NotesRepository {
  readonly notes = syncableTable("note");
}
