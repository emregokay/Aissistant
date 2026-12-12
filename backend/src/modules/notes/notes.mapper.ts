import { recordMapper, recordSchema } from "#core/sync/sync-entity.js";
import { noteDef } from "./notes.schema.js";

// Row → wire record per entity, and the record schemas the sync routes declare (@Returns).
export const notesRecords = {
  note: { schema: recordSchema(noteDef, "NoteRecord"), toRecord: recordMapper(noteDef) },
} as const;
