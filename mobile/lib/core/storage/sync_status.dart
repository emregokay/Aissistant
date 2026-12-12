/// Local sync marker of one entity row; `dirty` ≡ `!= synced`.
enum SyncStatus { synced, pending, failed }
