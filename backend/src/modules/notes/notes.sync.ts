import { Injectable } from "@nestjs/common";
import { syncEntity, type SyncEntity, type SyncEntitySource } from "#core/sync/sync-entity.js";
import { NotesRepository } from "./notes.repository.js";
import { noteDef } from "./notes.schema.js";

/** The notes entities the sync module applies and serves (ai-context/contracts.md §Syncable entities). Parents first. */
@Injectable()
export class NotesSync implements SyncEntitySource {
  readonly entities: readonly SyncEntity[];
  constructor(repo: NotesRepository) {
    this.entities = [syncEntity(noteDef, repo.notes)];
  }
}
