import { SYNC_ENTITY_NAMES, type SyncEntityName } from "#constants/sync.js";
import type { SyncEntity, SyncEntitySource } from "#core/sync/sync-entity.js";

/**
 * Every syncable entity, collected from the domain modules' exported `*Sync` providers (sync.module.ts). Built once
 * at boot and complete or not at all: an entity of contracts.md that no module serves stops the boot.
 */
export class SyncRegistry {
  private readonly byName = new Map<SyncEntityName, SyncEntity>();

  constructor(sources: readonly SyncEntitySource[]) {
    for (const entity of sources.flatMap((s) => s.entities)) {
      if (this.byName.has(entity.name)) throw new Error(`SYNC_REGISTRY_DUPLICATE: ${entity.name}`);
      this.byName.set(entity.name, entity);
    }
    const missing = SYNC_ENTITY_NAMES.filter((name) => !this.byName.has(name));
    if (missing.length > 0) throw new Error(`SYNC_REGISTRY_INCOMPLETE: ${missing.join(", ")}`);
  }

  get(name: SyncEntityName): SyncEntity { return this.byName.get(name)!; }   // complete by construction
  all(): readonly SyncEntity[] { return [...this.byName.values()]; }
}
