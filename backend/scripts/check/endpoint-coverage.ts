import { buildApp } from "../../src/main.js";

// Builds the api without listening: the contract's throw is the failure, and an uncaught throw exits 1.
const app = await buildApp();
await app.close();
process.exit(0);   // open clients keep the event loop alive
