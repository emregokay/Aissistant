// The identity module's public surface (architecture/folder-structure.md): other code imports only this file.
export { IdentityModule } from "./identity.module.js";
export { bootstrapOwner, ownerForSeed } from "./identity.service.js";
export { invalidateUserAuthCache } from "./user-auth-cache.js";
