import { Module } from "@nestjs/common";
import { NotesRepository } from "./notes.repository.js";
import { NotesSync } from "./notes.sync.js";

/** Notes by area and project. No routes yet: writes and reads go through `sync`. */
@Module({ providers: [NotesRepository, NotesSync], exports: [NotesSync] })
export class NotesModule {}
